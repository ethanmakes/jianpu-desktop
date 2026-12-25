import AppKit
import JianpuCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appState: AppState!
    private var overlayController: OverlayPanelController!
    private var statusBarController: StatusBarController!
    private var settingsController: SettingsWindowController!
    private var appearanceObservation: NSKeyValueObservation?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let state = AppState()
        self.appState = state
        self.overlayController = OverlayPanelController(appState: state)
        self.statusBarController = StatusBarController(appState: state)
        self.settingsController = SettingsWindowController(appState: state)

        statusBarController.onToggleOverlay = { [weak state] in
            state?.isOverlayVisible.toggle()
        }
        statusBarController.onOpenSearch = { [weak self] in
            self?.settingsController.show()
        }
        statusBarController.onOpenSettings = { [weak self] in
            self?.settingsController.show()
        }

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak state] _, _ in
            Task { @MainActor in
                state?.refreshSystemAppearance()
            }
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
