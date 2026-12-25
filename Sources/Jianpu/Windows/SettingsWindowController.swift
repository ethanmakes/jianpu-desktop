import AppKit
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let appState: AppState
    private let inputSourceManager: InputSourceManager
    private let onRecordingStateChanged: (Bool) -> Void
    private let onOpenAccessibilitySettings: () -> Void
    private let onRecheckAccessibility: () -> Void
    private var window: NSWindow?

    var onWillOpen: (() -> Void)?
    var onDidClose: (() -> Void)?

    init(
        appState: AppState,
        inputSourceManager: InputSourceManager,
        onRecordingStateChanged: @escaping (Bool) -> Void = { _ in },
        onOpenAccessibilitySettings: @escaping () -> Void = {},
        onRecheckAccessibility: @escaping () -> Void = {}
    ) {
        self.appState = appState
        self.inputSourceManager = inputSourceManager
        self.onRecordingStateChanged = onRecordingStateChanged
        self.onOpenAccessibilitySettings = onOpenAccessibilitySettings
        self.onRecheckAccessibility = onRecheckAccessibility
        super.init()
    }

    func show() {
        inputSourceManager.refreshAvailableSources()
        appState.accessibilityAuthorized = FollowPositionLocator.isAccessibilityTrusted()
        if appState.accessibilityAuthorized {
            appState.followPermissionNotice = nil
        }
        if window == nil {
            let hosting = NSHostingController(
                rootView: SettingsView(
                    appState: appState,
                    inputSourceManager: inputSourceManager,
                    onRecordingStateChanged: onRecordingStateChanged,
                    onOpenAccessibilitySettings: onOpenAccessibilitySettings,
                    onRecheckAccessibility: onRecheckAccessibility
                )
            )
            let win = NSWindow(contentViewController: hosting)
            win.title = "键谱设置"
            win.styleMask = [.titled, .closable, .miniaturizable]
            win.setContentSize(NSSize(width: 480, height: 640))
            win.center()
            win.isReleasedWhenClosed = false
            win.delegate = self
            self.window = win
        }

        appState.isSettingsOpen = true
        if appState.positionMode == .fixed {
            appState.isAdjustingPosition = true
        }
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
