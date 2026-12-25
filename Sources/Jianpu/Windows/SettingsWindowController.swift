import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let appState: AppState
    private let onRecordingStateChanged: (Bool) -> Void
    private var window: NSWindow?

    var onWillOpen: (() -> Void)?
    var onDidClose: (() -> Void)?

    init(appState: AppState, onRecordingStateChanged: @escaping (Bool) -> Void = { _ in }) {
        self.appState = appState
        self.onRecordingStateChanged = onRecordingStateChanged
        super.init()
    }

    func show() {
        if window == nil {
            let hosting = NSHostingController(
                rootView: SettingsView(
                    appState: appState,
                    onRecordingStateChanged: onRecordingStateChanged
                )
            )
            let win = NSWindow(contentViewController: hosting)
            win.title = "键谱设置"
            win.styleMask = [.titled, .closable, .miniaturizable]
            win.setContentSize(NSSize(width: 480, height: 580))
            win.center()
            win.isReleasedWhenClosed = false
            win.delegate = self
            self.window = win
        }

        appState.isSettingsOpen = true
        onWillOpen?()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onRecordingStateChanged(false)
        appState.isSettingsOpen = false
        onDidClose?()
    }
}
