import SwiftUI
import AppKit
import HotKey
import ServiceManagement

// Layout, colour and copy follow DESIGN.md → "Settings window".

/// Motion tokens (DESIGN.md → Motion).
enum Motion {
    /// Entering and leaving: strong ease-out.
    static let enter = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.2)
    /// Moving on screen: strong ease-in-out.
    static let move = Animation.timingCurve(0.77, 0, 0.175, 1, duration: 0.25)
    /// Hover fills.
    static let hover = Animation.timingCurve(0.25, 0.1, 0.25, 1, duration: 0.15)
}

enum SettingsPage: String, CaseIterable, Identifiable {
    case general, dictionary, models, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .dictionary: return "Dictionary"
        case .models:  return "Models"
        case .about:   return "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: return "keyboard"
        case .dictionary: return "character.book.closed"
        case .models:  return "waveform"
        case .about:   return "info.circle"
        }
    }

    var subtitle: String {
        switch self {
        case .general: return "How you start a dictation, and what Murmur listens with."
        case .dictionary: return "Names and words Murmur should spell your way."
        case .models:  return "Where your voice becomes text, and how that text gets cleaned up."
        case .about:   return "Hold your hotkey to record. Text lands wherever your cursor is."
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: SettingsStore
    @State private var page: SettingsPage =
        SettingsPage(rawValue: ProcessInfo.processInfo.environment["MURMUR_PREVIEW_PAGE"] ?? "") ?? .general

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(store: store, page: $page)
                .frame(width: 208)
            Rectangle()
                .fill(Color.primary.opacity(0.08))
                .frame(width: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    pageHeader
                    switch page {
                    case .general: GeneralPage(store: store)
                    case .dictionary: DictionaryPage(store: store)
                    case .models:  ModelsPage(store: store)
                    case .about:   AboutPage()
                    }
                }
                .padding(.horizontal, 40)
                .padding(.top, 52)
                .padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(page)
                .transition(.opacity.animation(Motion.enter))
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 760, maxWidth: .infinity, minHeight: 560, maxHeight: .infinity)
        .ignoresSafeArea()
        .onAppear {
            store.refreshModel()
            store.refreshLoginItem()
        }
        // Login Items can change in System Settings while this window is open.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            store.refreshLoginItem()
        }
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(page.title)
                .font(.system(size: 30, weight: .regular, design: .serif))
            Text(page.subtitle)
                .font(.system(size: 13))
                .foregroundStyle(Brand.muted)
        }
    }
}

// MARK: - Sidebar

private struct SettingsSidebar: View {
    @ObservedObject var store: SettingsStore
    @Binding var page: SettingsPage
    @Namespace private var selection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                QuotedMark(size: 30)
                Text("Murmur")
                    .font(.system(size: 15, weight: .semibold))
            }
            .padding(.horizontal, 18)
            .padding(.top, 52)
            .padding(.bottom, 22)

            VStack(spacing: 2) {
                ForEach(SettingsPage.allCases) { p in
                    SidebarRow(page: p, isSelected: page == p,
                               selection: reduceMotion ? nil : selection) {
                        // Reduce Motion: the highlight fades instead of sliding.
                        withAnimation(reduceMotion ? Motion.enter : Motion.move) { page = p }
                    }
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            VStack(alignment: .leading, spacing: 4) {
                Text(store.hotkeyParts.isEmpty ? "No hotkey set" : "Hold \(store.hotkeyLabel)")
                    .font(.system(size: 12, weight: .medium))
                Text("to dictate anywhere")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Brand.muted)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 18)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(SidebarMaterial())
    }
}

private struct SidebarRow: View {
    let page: SettingsPage
    let isSelected: Bool
    /// When set, the selected highlight slides between rows.
    let selection: Namespace.ID?
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: page.symbol)
                    .font(.system(size: 13, weight: .medium))
                    .frame(width: 18)
                Text(page.title)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isSelected ? Color.primary : Brand.muted)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color.primary.opacity(isHovered && !isSelected ? 0.05 : 0))
                        .animation(Motion.hover, value: isHovered)
                    if isSelected {
                        highlight
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder private var highlight: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.10))
        if let selection {
            shape.matchedGeometryEffect(id: "selection", in: selection)
        } else {
            shape
        }
    }
}

// MARK: - Pages

private struct GeneralPage: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HotkeyPanel(store: store)

            SettingsSection("Language") {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Dictation language")
                            .font(.system(size: 13, weight: .medium))
                        Text("The language you speak. Switch it from the menu bar too. Murmur never translates.")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Brand.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    LanguageGrid(selection: $store.language)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            SettingsSection("Microphone") {
                SettingsRow("Input gain",
                            detail: "Boosts sensitivity, useful when you're not close to your Mac.") {
                    HStack(spacing: 12) {
                        Slider(value: $store.inputGain, in: 1.0...5.0, step: 0.5)
                            .labelsHidden()
                            .frame(width: 150)
                            .tint(Brand.red)
                            .accessibilityLabel("Input gain")
                        Text(String(format: "%.1f×", store.inputGain))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Brand.muted)
                            .frame(width: 36, alignment: .trailing)
                    }
                }
            }

            SettingsSection("Startup") {
                SettingsRow("Open at login",
                            detail: store.loginItemNeedsApproval
                                ? "Waiting for your OK in System Settings, under Login Items."
                                : "Murmur starts in the menu bar when you log in.") {
                    if store.loginItemNeedsApproval {
                        Button("Open Login Items…") { SMAppService.openSystemSettingsLoginItems() }
                    } else {
                        Toggle("Open at login", isOn: $store.launchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .tint(Brand.red)
                    }
                }
            }

            SettingsSection("Context") {
                SettingsRow("Use clipboard as context",
                            detail: "Sends your clipboard text to the polishing model when you start recording, so it can fix misheard names. Turn it off if your clipboard often holds sensitive text.") {
                    Toggle("Use clipboard as context", isOn: $store.useClipboardContext)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .tint(Brand.red)
                }
            }
        }
    }
}

private struct ModelsPage: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            SettingsSection("Transcription") {
                SettingsRow("Engine", detail: transcriptionDetail) {
                    SelectMenu("Engine", selection: $store.transcriptionBackend, options: [
                        ("local", "Local (on-device)"),
                        ("groq", "Groq API"),
                    ])
                }
            }

            SettingsSection("Polishing") {
                SettingsRow("Backend", detail: polishingDetail) {
                    SelectMenu("Backend", selection: $store.polishingBackend, options: [
                        ("auto", "Auto"),
                        ("groq", "Groq"),
                        ("openrouter", "OpenRouter"),
                        ("off", "Off"),
                    ])
                }
            }
        }
    }

    private var transcriptionDetail: String {
        store.transcriptionBackend == "groq"
            ? "Uses whisper-large-v3 on Groq's servers. Needs a Groq API key and internet."
            : "Runs on your Mac, no internet needed. Parakeet for English, French, German, Italian and Spanish; Whisper for Swedish and Hungarian."
    }

    private var polishingDetail: String {
        // The store holds "—" until the backend reports a model.
        let model = store.polishingModel == "—" ? "the configured model" : store.polishingModel
        switch store.polishingBackend {
        case "off":        return "Polish disabled. Raw Whisper output is pasted as is."
        case "openrouter": return "Uses \(model) via OpenRouter."
        case "auto":       return "Uses \(model) via Groq, picked automatically from your API key."
        default:           return "Uses \(model) via Groq."
        }
    }
}

private struct AboutPage: View {
    @State private var isTrusted = Paster.isTrusted
    private let configURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent(".murmur/config.json")

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            HStack(spacing: 16) {
                QuotedMark(size: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Murmur")
                        .font(.system(size: 17, weight: .semibold))
                    Text("Version \(version)")
                        .font(.system(size: 12))
                        .foregroundStyle(Brand.muted)
                }
            }

            SettingsSection("Permissions") {
                SettingsRow("Accessibility",
                            detail: isTrusted
                                ? "Granted. Murmur can paste into any app."
                                : "Needed to paste text where your cursor is.") {
                    if isTrusted {
                        Label("Granted", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Brand.muted)
                    } else {
                        Button("Grant access…") { Paster.requestPermission() }
                    }
                }
            }

            SettingsSection("Files") {
                SettingsRow("Configuration", detail: "~/.murmur/config.json") {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([configURL])
                    }
                }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            isTrusted = Paster.isTrusted
        }
    }
}

// MARK: - Dictionary

private struct DictionaryPage: View {
    @ObservedObject var store: SettingsStore
    @State private var draft = ""
    @FocusState private var fieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var canAdd: Bool { !draft.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        SettingsSection("Words") {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Spell these my way")
                        .font(.system(size: 13, weight: .medium))
                    Text("Names, brands and jargon Murmur gets wrong. Murmur fixes them to your spelling when it cleans up the text, so add the words it actually misses.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: 8) {
                    TextField("Add a name or word", text: $draft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .focused($fieldFocused)
                        .onSubmit(add)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.03)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(Color.primary.opacity(fieldFocused ? 0.35 : 0.12), lineWidth: 1))
                        .animation(Motion.hover, value: fieldFocused)
                    InvertedButton("Add", action: add)
                        .disabled(!canAdd)
                        .opacity(canAdd ? 1 : 0.4)
                        .animation(Motion.hover, value: canAdd)
                }

                if store.vocabulary.isEmpty {
                    Text("No words yet. Try your company name, or a colleague's.")
                        .font(.system(size: 12.5))
                        .foregroundStyle(Brand.muted)
                        .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                } else {
                    FlowLayout(spacing: 8) {
                        ForEach(store.vocabulary, id: \.self) { word in
                            WordChip(word: word) {
                                withAnimation(Motion.enter) { store.removeWord(word) }
                            }
                            .transition(reduceMotion
                                        ? .opacity
                                        : .opacity.combined(with: .scale(scale: 0.96)))
                        }
                    }
                    Text(store.vocabulary.count == 1 ? "1 word" : "\(store.vocabulary.count) words")
                        .font(.system(size: 11.5))
                        .foregroundStyle(Brand.muted)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func add() {
        guard canAdd else { return }
        withAnimation(Motion.enter) { store.addWord(draft) }
        draft = ""
        fieldFocused = true
    }
}

/// One dictionary word with a remove button.
private struct WordChip: View {
    let word: String
    let onRemove: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 6) {
            Text(word)
                .font(.system(size: 13))
                .lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(isHovered ? Color.primary : Brand.muted)
                    .frame(width: 16, height: 16)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(word)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
        .frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(Color.primary.opacity(isHovered ? 0.08 : 0.05)))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
        .animation(Motion.hover, value: isHovered)
        .onHover { isHovered = $0 }
    }
}

/// The window's primary button: the inverted pair the hotkey panel's Change
/// button and the selected language use. Ink on Paper text in light mode,
/// Paper with Ink text in dark mode.
private struct InvertedButton: View {
    let title: String
    let action: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(colorScheme == .dark ? Brand.ink : Brand.paper)
                .padding(.horizontal, 16)
                .frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(colorScheme == .dark ? Brand.paper : Brand.ink))
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// Lays children out left to right, wrapping to a new line when the row is full.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let height = rows.last.map { $0.y + $0.height } ?? 0
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: bounds.minY + row.y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
        }
    }

    private struct Row { var indices: [Int] = []; var y: CGFloat = 0; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for (i, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            let needed = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if needed > maxWidth, !current.indices.isEmpty {
                rows.append(current)
                current = Row(y: current.y + current.height + spacing)
            }
            current.width = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.indices.append(i)
        }
        if !current.indices.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: - Language

/// Every language visible at once, four to a row. English first, the rest
/// alphabetical (DictationLanguage order).
private struct LanguageGrid: View {
    @Binding var selection: DictationLanguage
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
            ForEach(DictationLanguage.allCases) { lang in
                LanguageButton(language: lang, isSelected: selection == lang) {
                    withAnimation(Motion.enter) { selection = lang }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dictation language")
    }
}

/// Selected: the inverted pair the hotkey panel's Change button uses, Ink with
/// Paper text in light mode and Paper with Ink text in dark mode. Unselected:
/// outlined, with the sidebar's hover fill.
private struct LanguageButton: View {
    let language: DictationLanguage
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false
    @Environment(\.colorScheme) private var colorScheme

    private var selectedFill: Color { colorScheme == .dark ? Brand.paper : Brand.ink }
    private var selectedText: Color { colorScheme == .dark ? Brand.ink : Brand.paper }

    var body: some View {
        Button(action: action) {
            Text(language.name)
                .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? selectedText : Color.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isSelected
                              ? selectedFill
                              : Color.primary.opacity(isHovered ? 0.05 : 0))
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(Color.primary.opacity(isSelected ? 0 : 0.12), lineWidth: 1)
                }
                .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .animation(Motion.hover, value: isHovered)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Select menu

/// A dropdown drawn in the window's own language instead of the system's blue
/// popup button: the language buttons' outline and hover fill, the current
/// value, and a muted chevron. Opens a native menu with a checkmark on the
/// current option.
private struct SelectMenu: View {
    let title: String
    @Binding var selection: String
    let options: [(value: String, label: String)]
    @State private var isHovered = false

    init(_ title: String, selection: Binding<String>, options: [(value: String, label: String)]) {
        self.title = title
        self._selection = selection
        self.options = options
    }

    private var currentLabel: String {
        options.first { $0.value == selection }?.label ?? selection
    }

    var body: some View {
        Menu {
            Picker(title, selection: $selection) {
                ForEach(options, id: \.value) { option in
                    Text(option.label).tag(option.value)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 10) {
                Text(currentLabel)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.primary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(Brand.muted)
            }
            .padding(.leading, 12)
            .padding(.trailing, 10)
            .frame(height: 30)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(isHovered ? 0.07 : 0.03))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
            }
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .animation(Motion.hover, value: isHovered)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .onHover { isHovered = $0 }
        .accessibilityLabel(title)
        .accessibilityValue(currentLabel)
    }
}

// MARK: - Building blocks

/// A titled group of rows in one rounded container.
private struct SettingsSection<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
            VStack(spacing: 0) { content }
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.primary.opacity(0.04))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.09), lineWidth: 1)
                )
        }
    }
}

/// Label and explanation on the left, control on the right.
private struct SettingsRow<Control: View>: View {
    let title: String
    let detail: String?
    @ViewBuilder let control: Control

    init(_ title: String, detail: String? = nil, @ViewBuilder control: () -> Control) {
        self.title = title
        self.detail = detail
        self.control = control()
    }

    var body: some View {
        HStack(alignment: .center, spacing: 20) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                if let detail {
                    Text(detail)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            control
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}

// MARK: - Hotkey

/// The hotkey, shown as keycaps on an Ink panel. Click Change, press any key
/// or combo, done. Supports bare keys (F5), combos (⌥Space) and modifier-only
/// hotkeys (fn, ⌥), including the fn key.
@MainActor
private struct HotkeyPanel: View {
    @ObservedObject var store: SettingsStore
    @State private var isRecording = false
    @State private var localMonitor: Any?
    @State private var globalMonitor: Any?
    @State private var pendingModifiers: NSEvent.ModifierFlags = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Hotkey")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Brand.paper.opacity(0.72))
                Spacer()
                Button(action: toggleRecording) {
                    Text(isRecording ? "Cancel" : "Change")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(isRecording ? Brand.paper : Brand.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(isRecording ? Color.white.opacity(0.12) : Brand.paper))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            Group {
                if isRecording {
                    HStack(spacing: 12) {
                        PulsingDot()
                        Text("Press any key or combination")
                            .font(.system(size: 20, weight: .medium))
                            .foregroundStyle(Brand.paper)
                    }
                    .frame(height: 44)
                } else if store.hotkeyParts.isEmpty {
                    Text("Not set")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(Brand.paper.opacity(0.72))
                        .frame(height: 44)
                } else {
                    HStack(spacing: 8) {
                        ForEach(store.hotkeyParts, id: \.self) { Keycap(label: $0) }
                    }
                    // A new hotkey settles in instead of snapping.
                    .id(store.hotkeyLabel)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
                }
            }
            .animation(Motion.enter, value: isRecording)
            .animation(Motion.enter, value: store.hotkeyLabel)

            Text(isRecording
                 ? "Esc to cancel. Release modifiers alone to use them as the hotkey."
                 : "Hold to dictate. Double-tap to go hands-free.")
                .font(.system(size: 12.5))
                .foregroundStyle(Brand.paper.opacity(0.72))
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Brand.ink))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
        )
    }

    private func toggleRecording() {
        if isRecording { stopRecording(); return }
        isRecording = true
        pendingModifiers = []

        // Local monitor: fires when our Settings window has focus
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            Task { @MainActor in self.handleEvent(event) }
            return nil  // swallow so the key doesn't type into any field
        }
        // Global monitor: fires when another app has focus
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            Task { @MainActor in self.handleEvent(event) }
        }
    }

    private func handleEvent(_ event: NSEvent) {
        guard isRecording else { return }

        if event.type == .keyDown {
            if event.keyCode == 53 { stopRecording(); return }  // Escape = cancel
            let mods = event.modifierFlags.intersection([.control, .option, .shift, .command, .function])
            if let key = Key(carbonKeyCode: UInt32(event.keyCode)) {
                store.hotkeyKey = key
                store.modifiers = mods
            }
            pendingModifiers = []
            stopRecording()
        } else if event.type == .flagsChanged {
            let mods = event.modifierFlags.intersection([.control, .option, .shift, .command, .function])
            if !mods.isEmpty {
                // Modifier pressed: remember it in case no key follows
                pendingModifiers = mods
            } else if !pendingModifiers.isEmpty {
                // All modifiers released with no key pressed → modifier-only hotkey
                store.hotkeyKey = nil
                store.modifiers = pendingModifiers
                pendingModifiers = []
                stopRecording()
            }
        }
    }

    private func stopRecording() {
        isRecording = false
        pendingModifiers = []
        if let m = localMonitor  { NSEvent.removeMonitor(m); localMonitor = nil }
        if let m = globalMonitor { NSEvent.removeMonitor(m); globalMonitor = nil }
    }
}

/// Red dot that breathes while the panel waits for a key. Same rhythm as the
/// recording pill. Reduce Motion: a steady dot.
private struct PulsingDot: View {
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle()
            .fill(Brand.red)
            .frame(width: 9, height: 9)
            .opacity(dim ? 0.35 : 1)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { dim = true }
            }
    }
}

private struct Keycap: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.system(size: 18, weight: .medium, design: .monospaced))
            .foregroundStyle(Brand.paper)
            .padding(.horizontal, 14)
            .frame(minWidth: 48, minHeight: 44)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color.white.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
    }
}
