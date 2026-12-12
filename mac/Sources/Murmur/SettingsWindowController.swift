import AppKit
import SwiftUI

/// Manages the single Settings window. Reusing one window means clicking
/// the app / choosing Settings repeatedly just brings the existing window
/// forward instead of stacking duplicates.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let store: SettingsStore

    init(store: SettingsStore) {
        self.store = store
    }

    func show() {
        if window == nil {
            let view = SettingsView(store: store)
            let hosting = NSHostingController(rootView: view)
            // Window owns the size; SwiftUI fills it, title bar area included.
            hosting.sizingOptions = []
            let win = NSWindow(contentViewController: hosting)
            win.title = "Murmur Settings"
            // Full-height sidebar under the traffic lights (DESIGN.md → Settings window).
            win.styleMask = [.titled, .closable, .fullSizeContentView]
            win.titlebarAppearsTransparent = true
            win.titleVisibility = .hidden
            win.isMovableByWindowBackground = true
            win.setContentSize(NSSize(width: 760, height: 600))
            win.isReleasedWhenClosed = false
            win.center()
            window = win
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        store.refreshModel()
    }
}
