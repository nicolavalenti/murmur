import AppKit
import ApplicationServices

/// Simulates ⌘V in the currently focused app. Requires Accessibility permission
/// — macOS prompts on first use. After granting, the user must fully quit and
/// relaunch murmur for the permission to take effect.
enum Paster {
    /// Returns true if the OS believes we already have Accessibility permission.
    /// We use the non-prompting variant so we don't fire a dialog on every call;
    /// the real prompt happens when we post the CGEvent below.
    static var isTrusted: Bool {
        AXIsProcessTrusted()
    }

    /// Opens the System Settings pane where the user can enable Accessibility.
    static func requestPermission() {
        let prompt = "AXTrustedCheckOptionPrompt" as CFString
        let opts = [prompt: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
    }

    /// Paste `text` into the frontmost app, then put the clipboard back the way
    /// it was. Used by "Paste last dictation"; the recording flow has its own
    /// version because it must snapshot the clipboard at recording start.
    @MainActor
    static func paste(_ text: String) async {
        let pb = NSPasteboard.general
        let snapshot: [(NSPasteboard.PasteboardType, Data)] = (pb.types ?? []).compactMap { type in
            pb.data(forType: type).map { (type, $0) }
        }
        pb.clearContents()
        pb.setString(text, forType: .string)
        // Let the menu finish closing so focus is back on the target app.
        try? await Task.sleep(nanoseconds: 150_000_000)
        pasteCommandV()
        // Same 150ms the recording flow gives the target app to read the paste.
        try? await Task.sleep(nanoseconds: 150_000_000)
        pb.clearContents()
        if !snapshot.isEmpty {
            pb.declareTypes(snapshot.map { $0.0 }, owner: nil)
            for (type, data) in snapshot { pb.setData(data, forType: type) }
        }
    }

    static func pasteCommandV() {
        let src = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 0x09  // ANSI 'v'

        let down = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: true)
        down?.flags = .maskCommand
        let up = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: false)
        up?.flags = .maskCommand

        // .cghidEventTap posts at the lowest system level so it reaches
        // whichever app currently has focus — same layer real keystrokes use.
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }
}
