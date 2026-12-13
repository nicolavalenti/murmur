import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var pillController: PillController!
    private var hotkeyManager: HotkeyManager!
    private var statusItem: NSStatusItem!
    private var hotkeyHintItem: NSMenuItem?
    private var pasteLastItem: NSMenuItem?
    private let recentMenu = NSMenu()
    private let languageMenu = NSMenu()
    /// Murmur Red, #FF4545 (DESIGN.md → Colour).
    private static let murmurRed = NSColor(srgbRed: 1.0, green: 0.27, blue: 0.27, alpha: 1)
    private let backend = BackendProcess()
    private let settingsStore = SettingsStore()
    private lazy var settingsWindow = SettingsWindowController(store: settingsStore)
    private var cancellables = Set<AnyCancellable>()

    // Dual-mode recording: hold (press+hold) and toggle (double-tap, hands-free)
    private enum RecordingMode { case none, hold, toggle }
    private var recordingMode: RecordingMode = .none
    private var stopGraceTask: Task<Void, Never>?
    private let doubleTapWindow: TimeInterval = 0.35

    func applicationDidFinishLaunching(_ notification: Notification) {
        // UI preview for design work: settings window only, no backend, hotkey
        // or menu bar item, so it can run beside the installed app.
        // MURMUR_PREVIEW_SETTINGS=1 [MURMUR_PREVIEW_PAGE=models] [MURMUR_PREVIEW_APPEARANCE=light|dark]
        let env = ProcessInfo.processInfo.environment
        if env["MURMUR_PREVIEW_SETTINGS"] == "1" {
            switch env["MURMUR_PREVIEW_APPEARANCE"] {
            case "light": NSApp.appearance = NSAppearance(named: .aqua)
            case "dark":  NSApp.appearance = NSAppearance(named: .darkAqua)
            default: break
            }
            settingsWindow.show()
            return
        }

        backend.start()
        settingsStore.refreshModel()

        pillController = PillController()

        hotkeyManager = HotkeyManager(
            key: settingsStore.hotkeyKey,
            modifiers: settingsStore.modifiers,
            onPress: { [weak self] in
                Task { @MainActor in self?.handleHotkeyPress() }
            },
            onRelease: { [weak self] in
                Task { @MainActor in self?.handleHotkeyRelease() }
            }
        )

        // Re-register the Carbon hotkey whenever the user picks a new key or
        // toggles modifiers. Debounce so toggling several checkboxes at once
        // doesn't register/unregister in a tight loop.
        Publishers.CombineLatest(
            settingsStore.$hotkeyKey,
            settingsStore.$modifiers
        )
        .dropFirst()
        .debounce(for: .milliseconds(150), scheduler: DispatchQueue.main)
        .sink { [weak self] key, mods in
            guard let self else { return }
            self.hotkeyManager.reload(key: key, modifiers: mods)
            self.hotkeyHintItem?.title = self.hotkeyHint()
        }
        .store(in: &cancellables)

        setupMenuBar()

        if !Paster.isTrusted {
            showAccessibilityAlert()
        }

        print("murmur ready. Hold hotkey to dictate.")
    }

    func applicationWillTerminate(_ notification: Notification) {
        backend.stop()
    }

    /// Clicking Murmur in Finder/Dock/Spotlight while already running lands here.
    /// Without this, a `.accessory` app does nothing on reopen.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        settingsWindow.show()
        return true
    }

    private func handleHotkeyPress() {
        // Cancel any pending grace-period stop — a new keyDown arrived in time.
        stopGraceTask?.cancel()
        stopGraceTask = nil

        // If we're mid-processing (waiting on transcribe + polish), treat any
        // hotkey press as a cancel. Backend is synchronous and can't be
        // interrupted, but we drop the result on the Swift side and reset the UI
        // so the user isn't stuck staring at a spinner.
        if case .processing = pillController.state {
            recordingMode = .none
            pillController.cancelProcessing()
            return
        }

        switch recordingMode {
        case .toggle:
            // Single press stops hands-free recording.
            recordingMode = .none
            pillController.stopRecording()

        case .hold:
            // Second tap while grace window is open → go hands-free.
            // Recording continues uninterrupted; we just drop the scheduled stop.
            recordingMode = .toggle

        case .none:
            // First press → start recording in hold mode.
            recordingMode = .hold
            pillController.startRecording()
        }
    }

    private func handleHotkeyRelease() {
        guard recordingMode == .hold else { return }

        // Open a grace window: if the user taps again within the double-tap
        // interval, handleHotkeyPress cancels this task and switches to toggle
        // mode instead of stopping. Otherwise we stop normally.
        stopGraceTask = Task { [weak self] in
            guard let self else { return }
            try? await Task.sleep(nanoseconds: UInt64(self.doubleTapWindow * 1_000_000_000))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                if self.recordingMode == .hold {
                    self.recordingMode = .none
                    self.pillController.stopRecording()
                }
            }
        }
    }

    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility permission required"
        alert.informativeText = "Murmur needs Accessibility access to paste transcribed text into other apps.\n\nClick OK to open System Settings → Privacy & Security → Accessibility, enable Murmur, then quit and relaunch it."
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Later")
        if alert.runModal() == .alertFirstButtonReturn {
            Paster.requestPermission()
        }
    }

    // Menu layout and copy follow DESIGN.md → "Menu bar menu".
    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            let icon = NSImage(named: "murmur_menubar") ?? NSImage(systemSymbolName: "quote.closing", accessibilityDescription: "Murmur")
            icon?.isTemplate = true
            button.image = icon
            button.toolTip = "Murmur"
        }
        let menu = NSMenu()

        let header = NSMenuItem(title: "Murmur", action: nil, keyEquivalent: "")
        header.attributedTitle = NSAttributedString(
            string: "Murmur",
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.systemFontSize, weight: .semibold)]
        )
        menu.addItem(header)

        let hint = NSMenuItem(title: hotkeyHint(), action: nil, keyEquivalent: "")
        menu.addItem(hint)
        hotkeyHintItem = hint
        menu.addItem(.separator())

        // History (DESIGN.md → Menu bar menu). Contents refresh in menuNeedsUpdate.
        let pasteLast = NSMenuItem(title: "Paste last dictation", action: #selector(pasteLastDictation), keyEquivalent: "")
        pasteLast.target = self
        menu.addItem(pasteLast)
        pasteLastItem = pasteLast
        let recent = NSMenuItem(title: "Recent dictations", action: nil, keyEquivalent: "")
        recent.submenu = recentMenu
        menu.addItem(recent)
        menu.addItem(.separator())

        // Checkmark on the current language refreshes in menuNeedsUpdate.
        let language = NSMenuItem(title: "Language", action: nil, keyEquivalent: "")
        language.submenu = languageMenu
        menu.addItem(language)
        languageMenu.items = DictationLanguage.allCases.map { lang in
            let item = NSMenuItem(title: lang.name, action: #selector(selectLanguage(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = lang.rawValue
            return item
        }
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        if !Paster.isTrusted {
            menu.addItem(.separator())
            let item = NSMenuItem(title: "Grant Accessibility access…", action: #selector(openAccessibilitySettings), keyEquivalent: "")
            let warning = NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: "Warning")
            item.image = warning?.withSymbolConfiguration(.init(paletteColors: [Self.murmurRed]))
            item.target = self
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Murmur", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        let forceQuitItem = NSMenuItem(title: "Force Quit", action: #selector(forceQuit), keyEquivalent: "")
        forceQuitItem.target = self
        menu.addItem(forceQuitItem)
        menu.delegate = self
        statusItem.menu = menu
    }

    // MARK: - History menu

    /// Rebuild the history items every time the menu opens, so they always
    /// show the latest dictation.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        hotkeyHintItem?.title = hotkeyHint()
        for item in languageMenu.items {
            item.state = (item.representedObject as? String) == settingsStore.language.rawValue ? .on : .off
        }
        let history = HistoryStore.shared
        // No action = disabled (the menu auto-enables only items with one).
        pasteLastItem?.action = history.last == nil ? nil : #selector(pasteLastDictation)
        pasteLastItem?.toolTip = history.last.map { String($0.text.prefix(300)) }

        recentMenu.removeAllItems()
        if history.entries.isEmpty {
            recentMenu.addItem(NSMenuItem(title: "No dictations yet", action: nil, keyEquivalent: ""))
            return
        }
        recentMenu.addItem(NSMenuItem(title: "Click one to copy it", action: nil, keyEquivalent: ""))
        for entry in history.entries.prefix(10) {
            let item = NSMenuItem(title: recentTitle(entry), action: #selector(copyRecent(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = entry.text
            item.toolTip = String(entry.text.prefix(300))
            recentMenu.addItem(item)
        }
        recentMenu.addItem(.separator())
        let clear = NSMenuItem(title: "Clear history", action: #selector(clearHistory), keyEquivalent: "")
        clear.target = self
        recentMenu.addItem(clear)
    }

    @objc private func selectLanguage(_ sender: NSMenuItem) {
        guard let code = sender.representedObject as? String,
              let lang = DictationLanguage(rawValue: code) else { return }
        settingsStore.language = lang
    }

    /// "Slack · yeah I think that's fine, let's ship it on…"
    private func recentTitle(_ entry: HistoryStore.Entry) -> String {
        let oneLine = entry.text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        let short = oneLine.count > 50 ? String(oneLine.prefix(50)) + "…" : oneLine
        return entry.app.map { "\($0) · \(short)" } ?? short
    }

    @objc private func pasteLastDictation() {
        guard let last = HistoryStore.shared.last else { return }
        guard Paster.isTrusted else {
            // Can't paste without Accessibility: copy so the text isn't stuck.
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(last.text, forType: .string)
            return
        }
        Task { await Paster.paste(last.text) }
    }

    @objc private func copyRecent(_ sender: NSMenuItem) {
        guard let text = sender.representedObject as? String else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    @objc private func clearHistory() {
        HistoryStore.shared.clear()
    }

    private func hotkeyHint() -> String {
        let label = settingsStore.hotkeyLabel
        guard !label.isEmpty else { return "Set a hotkey in Settings" }
        // Name the language only when it isn't the default, so a non-English
        // setting is never a surprise.
        let lang = settingsStore.language
        return lang == .english ? "Hold \(label) to dictate" : "Hold \(label) to dictate in \(lang.name)"
    }

    @objc private func openSettings() {
        settingsWindow.show()
    }

    @objc private func openAccessibilitySettings() {
        Paster.requestPermission()
    }

    @objc private func forceQuit() {
        // SIGKILL + immediate exit. Avoids waitUntilExit() blocking the main
        // thread when the backend is mid-transcribe (the very state where users
        // need force-quit most). Spinning wheel on the menu is gone.
        backend.kill()
        exit(0)
    }
}
