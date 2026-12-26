import AppKit
import JianpuCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appState: AppState!
    private var overlayController: OverlayPanelController!
    private var statusBarController: StatusBarController!
    private var inputSourceManager: InputSourceManager!
    private var typingFollowController: TypingFollowController!
    private var searchController: SearchWindowController!
    private var settingsController: SettingsWindowController!
    private var hotKeyManager: HotKeyManager!
    private var onboardingController: OnboardingWindowController!
    private var appearanceObservation: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let state = AppState()
        self.appState = state
        self.overlayController = OverlayPanelController(appState: state)
        self.statusBarController = StatusBarController(appState: state)
        self.inputSourceManager = InputSourceManager(appState: state)
        self.typingFollowController = TypingFollowController(appState: state)
        self.searchController = SearchWindowController(
            appState: state,
            inputSourceManager: inputSourceManager
        )
        self.hotKeyManager = HotKeyManager(appState: state)

        self.settingsController = SettingsWindowController(
            appState: state,
            inputSourceManager: inputSourceManager,
            onOpenAccessibilitySettings: {
                FollowPositionLocator.openAccessibilitySettings()
            },
            onRecheckAccessibility: { [weak typingFollowController] in
                typingFollowController?.recheckAccessibilityPermission()
            }
        )
        self.onboardingController = OnboardingWindowController(appState: state)

        // Wire typing follow controller
        typingFollowController.isInputSourceAllowed = { [weak inputSourceManager] in
            inputSourceManager?.isCurrentInputSourceAllowed() ?? true
        }
        typingFollowController.onAutoShow = { [weak state] in
            state?.isOverlayVisible = true
        }
        typingFollowController.onAutoHide = { [weak state] in
            state?.isOverlayVisible = false
        }
        typingFollowController.onCheckScreenReposition = { [weak overlayController] in
            overlayController?.repositionInFollowModeIfVisible(onlyIfScreenChanged: true)
        }

        inputSourceManager.onInputSourceChanged = { [weak typingFollowController] allowed in
            typingFollowController?.handleInputSourceChanged(isAllowed: allowed)
        }

        searchController.onVisibilityChanged = { [weak typingFollowController] isSearchOpen in
            typingFollowController?.setSearchOpen(isSearchOpen)
        }

        let manualToggleHandler: () -> Void = { [weak state, weak inputSourceManager, weak typingFollowController, weak settingsController] in
            guard let state else { return }
            settingsController?.noteUserDidManuallyToggleOverlay()
            let willBecomeVisible = !state.isOverlayVisible
            typingFollowController?.handleManualToggle(willBecomeVisible: willBecomeVisible)
            inputSourceManager?.userDidManuallyToggleOverlay()
        }

        hotKeyManager.onMainHotKey = manualToggleHandler
        hotKeyManager.onSearchHotKey = { [weak searchController] in
            searchController?.toggle()
        }
        hotKeyManager.onAdjustPositionHotKey = { [weak state] in
            guard let state else { return }
            state.isAdjustingPosition.toggle()
            if state.isAdjustingPosition && !state.isOverlayVisible {
                state.isOverlayVisible = true
            }
        }

        statusBarController.onToggleOverlay = manualToggleHandler
        statusBarController.onOpenSearch = { [weak searchController] in
            searchController?.open()
        }
        statusBarController.onOpenSettings = { [weak self] in
            self?.settingsController.show()
        }

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak state] _, _ in
            Task { @MainActor in
                state?.refreshSystemAppearance()
            }
        }

        if !state.hasCompletedOnboarding && state.mainHotKey == nil {
            onboardingController.show()
        }
    }

    func applicationDidResignActive(_ notification: Notification) {
        if appState?.activeRecordingSlot != nil {
            appState.activeRecordingSlot = nil
        }
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
