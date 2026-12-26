import AppKit
import Combine
import JianpuCore
import SwiftUI

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate {
    private let appState: AppState
    private let inputSourceManager: InputSourceManager
    private let onOpenAccessibilitySettings: () -> Void
    private let onRecheckAccessibility: () -> Void
    private var window: NSWindow?
    private var didOpenTemporaryPreview = false
    private var didUnlockAdjustingForSettings = false
    private var cancellables = Set<AnyCancellable>()

    var onWillOpen: (() -> Void)?
    var onDidClose: (() -> Void)?

    init(
        appState: AppState,
        inputSourceManager: InputSourceManager,
        onOpenAccessibilitySettings: @escaping () -> Void = {},
        onRecheckAccessibility: @escaping () -> Void = {}
    ) {
        self.appState = appState
        self.inputSourceManager = inputSourceManager
        self.onOpenAccessibilitySettings = onOpenAccessibilitySettings
        self.onRecheckAccessibility = onRecheckAccessibility
        super.init()

        appState.$positionMode
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                guard let self, self.appState.isSettingsOpen else { return }
                if mode == .follow, self.didOpenTemporaryPreview {
                    self.didOpenTemporaryPreview = false
                    self.appState.isOverlayVisible = false
                }
            }
            .store(in: &cancellables)
    }

    func noteUserDidManuallyToggleOverlay() {
        didOpenTemporaryPreview = false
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

        let wasAlreadyOpen = appState.isSettingsOpen
        appState.isSettingsOpen = true
        if appState.positionMode == .fixed {
            if !wasAlreadyOpen && !appState.isOverlayVisible {
                didOpenTemporaryPreview = true
                appState.isOverlayVisible = true
            }
            if !wasAlreadyOpen && !appState.isAdjustingPosition {
                didUnlockAdjustingForSettings = true
                appState.isAdjustingPosition = true
            }
        }
        onWillOpen?()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowDidResignKey(_ notification: Notification) {
        if appState.activeRecordingSlot != nil {
            appState.activeRecordingSlot = nil
        }
    }

    func windowWillClose(_ notification: Notification) {
        appState.activeRecordingSlot = nil
        appState.isSettingsOpen = false
        if didUnlockAdjustingForSettings {
            didUnlockAdjustingForSettings = false
            appState.isAdjustingPosition = false
        }
        if didOpenTemporaryPreview {
            didOpenTemporaryPreview = false
            if appState.positionMode == .fixed && appState.isOverlayVisible {
                appState.isOverlayVisible = false
            }
        }
        onDidClose?()
    }
}
