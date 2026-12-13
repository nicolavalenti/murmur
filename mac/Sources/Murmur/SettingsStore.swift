import AppKit
import Combine
import HotKey
import ServiceManagement

/// User-visible settings. Hotkey is Swift-side only (UserDefaults).
/// Polishing model is read from the backend's /settings endpoint.
@MainActor
final class SettingsStore: ObservableObject {
    /// nil means modifier-only mode (no key required).
    @Published var hotkeyKey: Key? {
        didSet {
            let stored = hotkeyKey.map { Int($0.carbonKeyCode) } ?? -1
            UserDefaults.standard.set(stored, forKey: "hotkey.keyCode")
        }
    }
    @Published var modifiers: NSEvent.ModifierFlags {
        didSet { UserDefaults.standard.set(Int(modifiers.rawValue), forKey: "hotkey.modifiers") }
    }
    @Published var polishingModel: String = "—"
    @Published var transcriptionBackend: String = "local" {
        didSet {
            guard !suppressBackendSync else { return }
            Task { try? await backend.updateTranscriptionBackend(transcriptionBackend) }
        }
    }
    @Published var polishingBackend: String = "auto" {
        didSet {
            guard !suppressBackendSync else { return }
            Task { try? await backend.updatePolishingBackend(polishingBackend) }
        }
    }
    @Published var inputGain: Double {
        didSet {
            UserDefaults.standard.set(inputGain, forKey: "input.gain")
            Task { try? await backend.updateGain(inputGain) }
        }
    }
    /// When true, the clipboard text at recording start is sent to the backend
    /// as context for proper-noun correction. Suppress flag prevents the didSet
    /// from POSTing back to the backend when we're just hydrating from /settings.
    @Published var useClipboardContext: Bool {
        didSet {
            UserDefaults.standard.set(useClipboardContext, forKey: "context.useClipboard")
            guard !suppressBackendSync else { return }
            Task { try? await backend.updateUseClipboardContext(useClipboardContext) }
        }
    }
    /// Whisper language code for dictation. Lives in the backend config; the
    /// menu bar and the settings window both read and write it here.
    @Published var language: DictationLanguage = .english {
        didSet {
            guard !suppressBackendSync, language != oldValue else { return }
            Task { try? await backend.updateLanguage(language.rawValue) }
        }
    }
    /// Dictionary: names and words Whisper is hinted to spell this way.
    /// Lives in the backend config ("vocabulary").
    @Published private(set) var vocabulary: [String] = [] {
        didSet {
            guard !suppressBackendSync, vocabulary != oldValue else { return }
            let words = vocabulary
            Task { try? await backend.updateVocabulary(words) }
        }
    }

    /// Adds a word. Typing an existing word in a different case replaces its
    /// spelling instead of adding a duplicate ("claude code" → "Claude Code").
    func addWord(_ raw: String) {
        let word = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !word.isEmpty else { return }
        if let i = vocabulary.firstIndex(where: { $0.lowercased() == word.lowercased() }) {
            vocabulary[i] = word
        } else {
            vocabulary.append(word)
        }
    }

    func removeWord(_ word: String) {
        vocabulary.removeAll { $0 == word }
    }

    /// Open at login, via the system's login items (SMAppService). macOS owns
    /// the real state: the user can also change it in System Settings, so it
    /// is read back from there instead of stored here.
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet {
            guard !applyingLoginStatus, launchAtLogin != oldValue else { return }
            do {
                if launchAtLogin {
                    try SMAppService.mainApp.register()
                } else {
                    try SMAppService.mainApp.unregister()
                }
            } catch {
                print("[murmur] login item change failed: \(error)")
            }
            refreshLoginItem()
        }
    }
    /// Registered, but waiting for the user to allow it in System Settings.
    @Published private(set) var loginItemNeedsApproval = false
    private var applyingLoginStatus = false

    func refreshLoginItem() {
        let status = SMAppService.mainApp.status
        applyingLoginStatus = true
        launchAtLogin = status == .enabled || status == .requiresApproval
        applyingLoginStatus = false
        loginItemNeedsApproval = status == .requiresApproval
    }

    private var suppressBackendSync = false

    private let backend = BackendClient()

    init() {
        let defaults = UserDefaults.standard
        let storedCode = defaults.object(forKey: "hotkey.keyCode") as? Int
        if let storedCode, storedCode == -1 {
            self.hotkeyKey = nil  // modifier-only
        } else if let storedCode, storedCode >= 0, let k = Key(carbonKeyCode: UInt32(storedCode)) {
            self.hotkeyKey = k
        } else {
            self.hotkeyKey = .space
        }
        if let raw = defaults.object(forKey: "hotkey.modifiers") as? Int {
            self.modifiers = NSEvent.ModifierFlags(rawValue: UInt(raw))
        } else {
            self.modifiers = [.control, .option]
        }
        self.inputGain = defaults.object(forKey: "input.gain") as? Double ?? 1.0
        self.useClipboardContext = defaults.object(forKey: "context.useClipboard") as? Bool ?? true
        // Design preview only: sample words, since no backend runs there.
        if let sample = ProcessInfo.processInfo.environment["MURMUR_PREVIEW_VOCABULARY"] {
            self.vocabulary = sample.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        }
    }

    /// The hotkey as separate keys, e.g. ["⌃", "⌥", "Space"]. Empty when none is set.
    var hotkeyParts: [String] {
        var parts: [String] = []
        if modifiers.contains(.function) { parts.append("fn") }
        if modifiers.contains(.control)  { parts.append("⌃") }
        if modifiers.contains(.option)   { parts.append("⌥") }
        if modifiers.contains(.shift)    { parts.append("⇧") }
        if modifiers.contains(.command)  { parts.append("⌘") }
        if let hotkeyKey { parts.append(HotkeyKeyOption.from(key: hotkeyKey).rawValue) }
        return parts
    }

    /// Human-readable hotkey, e.g. "⌃ ⌥ Space". Empty when none is set.
    var hotkeyLabel: String { hotkeyParts.joined(separator: " ") }

    func refreshModel() {
        Task { [weak self] in
            guard let self else { return }
            // Retry for up to ~15 seconds — the backend process needs a moment
            // to start uvicorn after the app launches.
            let delays: [UInt64] = [500, 1000, 2000, 3000, 4000, 5000]
            for (i, delay) in delays.enumerated() {
                do {
                    let s = try await self.backend.getSettings()
                    self.polishingModel = s.polishing_model ?? "—"
                    // Hydrate from backend without triggering POST-back loops.
                    self.suppressBackendSync = true
                    defer { self.suppressBackendSync = false }
                    if let gain = s.input_gain { self.inputGain = gain }
                    if let ctx = s.use_clipboard_context { self.useClipboardContext = ctx }
                    if let tb = s.transcription_backend { self.transcriptionBackend = tb }
                    if let pb = s.polishing_backend { self.polishingBackend = pb }
                    if let words = s.vocabulary { self.vocabulary = words }
                    if let code = s.language, let lang = DictationLanguage(rawValue: code) {
                        self.language = lang
                    }
                    return
                } catch {
                    if i == delays.count - 1 {
                        self.polishingModel = "(backend not ready)"
                    } else {
                        try? await Task.sleep(nanoseconds: delay * 1_000_000)
                    }
                }
            }
        }
    }
}

/// Languages offered for dictation, as Whisper language codes. English first
/// (the default), the rest alphabetical. The backend keeps the same list in
/// config.LANGUAGES and rejects anything else; change both together.
enum DictationLanguage: String, CaseIterable, Identifiable {
    case english = "en"
    case french = "fr"
    case german = "de"
    case hungarian = "hu"
    case italian = "it"
    case spanish = "es"
    case swedish = "sv"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .english:   return "English"
        case .french:    return "French"
        case .german:    return "German"
        case .hungarian: return "Hungarian"
        case .italian:   return "Italian"
        case .spanish:   return "Spanish"
        case .swedish:   return "Swedish"
        }
    }
}

/// Keys we offer in the picker. Keep it short — full keyboard would be noise.
/// `.none` means modifier-only mode (no key required — hold modifier to record).
enum HotkeyKeyOption: String, CaseIterable, Identifiable {
    case none = "Modifier only"
    case space = "Space"
    case f1 = "F1"
    case f2 = "F2"
    case f3 = "F3"
    case f4 = "F4"
    case f5 = "F5"
    case f6 = "F6"
    case f7 = "F7"
    case f8 = "F8"
    case f9 = "F9"
    case f10 = "F10"
    case f11 = "F11"
    case f12 = "F12"
    case backtick = "`"

    var id: String { rawValue }

    var key: Key? {
        switch self {
        case .none: return nil
        case .space: return .space
        case .f1: return .f1
        case .f2: return .f2
        case .f3: return .f3
        case .f4: return .f4
        case .f5: return .f5
        case .f6: return .f6
        case .f7: return .f7
        case .f8: return .f8
        case .f9: return .f9
        case .f10: return .f10
        case .f11: return .f11
        case .f12: return .f12
        case .backtick: return .grave
        }
    }

    static func from(key: Key?) -> HotkeyKeyOption {
        guard let key else { return .none }
        return allCases.first { $0.key == key } ?? .space
    }
}
