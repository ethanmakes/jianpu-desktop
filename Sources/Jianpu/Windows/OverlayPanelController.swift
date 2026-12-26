import AppKit
import Combine
import JianpuCore
import SwiftUI

/// Borderless, non-activating floating panel that never steals focus.
final class FloatingOverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isReleasedWhenClosed = false
        ignoresMouseEvents = true
        isMovableByWindowBackground = false
        animationBehavior = .none
    }
}

/// Container NSView placing NSVisualEffectView as an independent sibling BELOW the SwiftUI text layer
/// so Glass theme translucency only affects the vibrancy layer while text stays 100% opaque.
final class OverlayContainerView: NSView {
    let visualEffectView: NSVisualEffectView
    let hostingView: NSHostingView<OverlayContentView>

    init(appState: AppState) {
        self.visualEffectView = NSVisualEffectView()
        self.hostingView = NSHostingView(rootView: OverlayContentView(appState: appState))
        super.init(frame: .zero)

        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        visualEffectView.material = .hudWindow
        visualEffectView.blendingMode = .behindWindow
        visualEffectView.state = .active
        visualEffectView.wantsLayer = true
        visualEffectView.layer?.cornerRadius = 14
        visualEffectView.layer?.masksToBounds = true
        visualEffectView.translatesAutoresizingMaskIntoConstraints = false

        hostingView.translatesAutoresizingMaskIntoConstraints = false
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        // Sibling hierarchy: visualEffectView below, hostingView above (NOT a subview of visualEffectView)
        addSubview(visualEffectView)
        addSubview(hostingView)

        NSLayoutConstraint.activate([
            visualEffectView.leadingAnchor.constraint(equalTo: leadingAnchor),
            visualEffectView.trailingAnchor.constraint(equalTo: trailingAnchor),
            visualEffectView.topAnchor.constraint(equalTo: topAnchor),
            visualEffectView.bottomAnchor.constraint(equalTo: bottomAnchor),

            hostingView.leadingAnchor.constraint(equalTo: leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: trailingAnchor),
            hostingView.topAnchor.constraint(equalTo: topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: bottomAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateBackdrop(isGlass: Bool, opacity: Double) {
        visualEffectView.isHidden = !isGlass
        visualEffectView.alphaValue = CGFloat(opacity)
    }
}

@MainActor
final class OverlayPanelController: NSObject, NSWindowDelegate {
    private let appState: AppState
    private let panel: FloatingOverlayPanel
    private let containerView: OverlayContainerView
    private var cancellables = Set<AnyCancellable>()
    private var animationGeneration: UInt64 = 0
    private var isUpdatingFrame = false
    private var lastLocatedScreenFrame: CGRect?

    private static let shuangpinIndexSize = NSSize(width: 600, height: 420)
    private static let shuangpinKeyboardSize = NSSize(width: 760, height: 288)
    private static let wubiSize = NSSize(width: 650, height: 424)

    init(appState: AppState) {
        self.appState = appState
        let initialSize = Self.defaultSize(for: appState.currentScheme, displayMode: appState.displayMode)
        self.panel = FloatingOverlayPanel(contentRect: NSRect(origin: .zero, size: initialSize))
        self.containerView = OverlayContainerView(appState: appState)
        super.init()

        panel.contentView = containerView
        panel.delegate = self

        applyFrameForCurrentMode()
        syncBackdrop()
        syncInteractivity()
        bindState()
    }

    private static func defaultSize(for scheme: AnyScheme, displayMode: DisplayMode) -> NSSize {
        if scheme.isWubi { return wubiSize }
        switch displayMode {
        case .index: return shuangpinIndexSize
        case .keyboard: return shuangpinKeyboardSize
        }
    }

    private func bindState() {
        appState.$themeSelection
            .combineLatest(appState.$opacity, appState.$systemIsDark)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _ in
                self?.syncBackdrop()
            }
            .store(in: &cancellables)

        appState.$isAdjustingPosition
            .removeDuplicates()
            .sink { [weak self] isAdjusting in
                self?.syncInteractivity(isInteractive: isAdjusting)
            }
            .store(in: &cancellables)

        appState.$schemeID
            .combineLatest(appState.$displayMode)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in
                guard let self else { return }
                if self.appState.positionMode == .follow {
                    if self.appState.isAdjustingPosition {
                        self.resizePreservingOrigin()
                    } else if self.appState.isOverlayVisible {
                        self.applyFollowPositionFrame(onlyIfScreenChanged: false)
                    } else {
                        self.resizePreservingOrigin()
                    }
                } else {
                    self.applyFrameForCurrentMode()
                }
            }
            .store(in: &cancellables)

        appState.$isOverlayVisible
            .removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in
                if visible {
                    self?.showPanel()
                } else {
                    if self?.appState.isAdjustingPosition == true {
                        self?.appState.isAdjustingPosition = false
                    }
                    self?.hidePanel()
                }
            }
            .store(in: &cancellables)

        NSWorkspace.shared.notificationCenter
            .publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] notification in
                guard let self else { return }
                let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
                self.repositionInFollowModeIfVisible(onlyIfScreenChanged: false)
            }
            .store(in: &cancellables)
    }

    private func syncBackdrop() {
        let theme = appState.resolvedTheme
        containerView.updateBackdrop(isGlass: theme.isGlass, opacity: appState.opacity)
        panel.invalidateShadow()
    }

    private func syncInteractivity(isInteractive: Bool? = nil) {
        let interactive = isInteractive ?? appState.isOverlayInteractive
        panel.ignoresMouseEvents = !interactive
        // Keep window-background dragging disabled so only the top title bar drags the window.
        panel.isMovableByWindowBackground = false
    }

    private func applyFrameForCurrentMode() {
        isUpdatingFrame = true
        defer { isUpdatingFrame = false }

        let baseSize = Self.defaultSize(for: appState.currentScheme, displayMode: appState.displayMode)

        if appState.currentScheme.isWubi {
            let origin = appState.wubiOrigin.map { clampOrigin($0, size: baseSize) }
                ?? defaultOrigin(for: baseSize)
            panel.setFrame(NSRect(origin: origin, size: baseSize), display: true)
            return
        }

        if let saved = appState.savedFrame(for: appState.displayMode) {
            let size = NSSize(
                width: max(baseSize.width, saved.size.width),
                height: max(baseSize.height, saved.size.height)
            )
            let origin = clampOrigin(saved.origin, size: size)
            panel.setFrame(NSRect(origin: origin, size: size), display: true)
        } else if appState.displayMode == .index, let legacyOrigin = appState.savedOrigin {
            let origin = clampOrigin(legacyOrigin, size: baseSize)
            panel.setFrame(NSRect(origin: origin, size: baseSize), display: true)
        } else {
            let origin = defaultOrigin(for: baseSize)
            panel.setFrame(NSRect(origin: origin, size: baseSize), display: true)
        }
    }

    private func defaultOrigin(for size: NSSize) -> NSPoint {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = visible.midX - size.width / 2
        let y = visible.minY + (visible.height - size.height) * 0.42
        return NSPoint(x: round(x), y: round(y))
    }

    private func clampOrigin(_ origin: CGPoint, size: NSSize) -> NSPoint {
        let candidateRect = NSRect(origin: origin, size: size)
        // Check if at least part of the panel is visible on any screen
        for screen in NSScreen.screens {
            let vf = screen.visibleFrame
            if vf.intersects(candidateRect) {
                let x = min(max(origin.x, vf.minX - size.width + 60), vf.maxX - 60)
                let y = min(max(origin.y, vf.minY - size.height + 60), vf.maxY - 40)
                return NSPoint(x: round(x), y: round(y))
            }
        }
        let vf = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = min(max(origin.x, vf.minX), vf.maxX - size.width)
        let y = min(max(origin.y, vf.minY), vf.maxY - size.height)
        return NSPoint(x: round(x), y: round(y))
    }

    private func resizePreservingOrigin() {
        isUpdatingFrame = true
        defer { isUpdatingFrame = false }
        let targetSize = Self.defaultSize(for: appState.currentScheme, displayMode: appState.displayMode)
        let origin = clampOrigin(panel.frame.origin, size: targetSize)
        panel.setFrame(NSRect(origin: origin, size: targetSize), display: true)
    }

    private func showPanel() {
        animationGeneration &+= 1
        if appState.positionMode == .follow {
            if !panel.isVisible || !appState.isAdjustingPosition {
                applyFollowPositionFrame(onlyIfScreenChanged: false)
            }
        } else {
            applyFrameForCurrentMode()
        }
        syncBackdrop()
        syncInteractivity()

        if !panel.isVisible {
            panel.alphaValue = 0
            panel.orderFrontRegardless()
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = 1.0
        }
    }

    func repositionInFollowModeIfVisible(onlyIfScreenChanged: Bool) {
        guard appState.positionMode == .follow,
              appState.isOverlayVisible,
              panel.isVisible,
              !appState.isAdjustingPosition else {
            return
        }
        applyFollowPositionFrame(onlyIfScreenChanged: onlyIfScreenChanged)
    }

    private func applyFollowPositionFrame(onlyIfScreenChanged: Bool = false) {
        isUpdatingFrame = true
        defer { isUpdatingFrame = false }

        let baseSize = Self.defaultSize(for: appState.currentScheme, displayMode: appState.displayMode)
        let size: NSSize
        if !appState.currentScheme.isWubi, let saved = appState.savedFrame(for: appState.displayMode) {
            size = NSSize(
                width: max(baseSize.width, saved.size.width),
                height: max(baseSize.height, saved.size.height)
            )
        } else {
            size = baseSize
        }

        let located = FollowPositionLocator.locateOverlayOrigin(
            panelSize: size,
            verticalOffset: CGFloat(appState.followVerticalOffset)
        )
        if onlyIfScreenChanged,
           let lastScreen = lastLocatedScreenFrame,
           lastScreen == located.screenFrame {
            return
        }
        lastLocatedScreenFrame = located.screenFrame
        panel.setFrame(NSRect(origin: located.origin, size: size), display: true)
    }

    private func hidePanel() {
        guard panel.isVisible else { return }
        animationGeneration &+= 1
        let generation = animationGeneration
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.12
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self,
                      self.animationGeneration == generation,
                      !self.appState.isOverlayVisible else {
                    return
                }
                self.panel.orderOut(nil)
                self.panel.alphaValue = 1.0
            }
        })
    }

    func windowDidMove(_ notification: Notification) {
        guard panel.isVisible, !isUpdatingFrame else { return }
        // Only persist coordinates in fixed mode so temporary follow-mode adjustments never pollute fixed positions
        guard appState.positionMode == .fixed else { return }
        if appState.currentScheme.isWubi {
            appState.wubiOrigin = panel.frame.origin
        } else {
            appState.setSavedFrame(panel.frame, for: appState.displayMode)
        }
    }

    func windowDidResize(_ notification: Notification) {
        guard panel.isVisible, !isUpdatingFrame, appState.positionMode == .fixed, !appState.currentScheme.isWubi else { return }
        appState.setSavedFrame(panel.frame, for: appState.displayMode)
    }
}
