import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let appState: AppState
    private let inputSourceManager: InputSourceManager
    private let onRecordingStateChanged: (Bool) -> Void
    private var window: NSWindow?

    var onWillOpen: (() -> Void)?
    var onDidClose: (() -> Void)?

    init(
        appState: AppState,
        inputSourceManager: InputSourceManager,
        onRecordingStateChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self.appState = appState
        self.inputSourceManager = inputSourceManager
        self.onRecordingStateChanged = onRecordingStateChanged
        super.init()
    }

    func show() {
        inputSourceManager.refreshAvailableSources()
        if window == nil {
            let hosting = NSHostingController(
                rootView: SettingsView(
                    appState: appState,
                    inputSourceManager: inputSourceManager,
                    onRecordingStateChanged: onRecordingStateChanged
                )
            )
            let win = NSWindow(contentViewController: hosting)
            win.title = "键谱设置"
            win.styleMask = [.titled, .closable, .miniaturizable]
            win.setContentSize(NSSize(width: 480, height: 620))
            win.center()
            win.isReleasedWhenClosed = false
            win.delegate = self
            self.window = win
        }

        appState.isSettingsOpen = true
        appState.isAdjustingPosition = true
        onWillOpen?()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onRecordingStateChanged(false)
        appState.isSettingsOpen = false
        appState.isAdjustingPosition = false
        onDidClose?()
    }
}
