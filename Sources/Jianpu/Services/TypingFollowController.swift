import AppKit
import Combine
import Foundation
import JianpuCore

/// Monitors typing cadence (start typing / idle timeout) for automatic follow mode.
/// Privacy guarantee: never inspects characters, never stores or transmits any keystrokes.
@MainActor
final class TypingFollowController {
    private let appState: AppState
    private var globalMonitor: Any?
    private var idleTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    private var isPaused = false
    private var isManuallyHiddenInSession = false
    private var lastKeystrokeDate: Date?

    var isInputSourceAllowed: (() -> Bool)?
    var onAutoShow: (() -> Void)?
    var onAutoHide: (() -> Void)?

    /// Virtual keyCodes for A–Z and ';' (used for 'ing' in Microsoft/Sogou/Ziguang).
    private static let letterKeyCodes: Set<UInt16> = [
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9,
        11, 12, 13, 14, 15, 16, 17,
        31, 32, 34, 35, 37, 38, 40, 41, 45, 46
    ]

    /// Continuation keys (Space, Delete, Return, 1–9) that keep an active typing session alive.
    private static let continuationKeyCodes: Set<UInt16> = [
        18, 19, 20, 21, 22, 23, 25, 26, 28, 29, 36, 49, 51
    ]

    init(appState: AppState) {
        self.appState = appState
        self.appState.accessibilityAuthorized = FollowPositionLocator.isAccessibilityTrusted()

        // If user previously saved follow mode but permission was revoked (e.g. after rebuild),
        // gracefully fall back to fixed mode without nagging popups.
        if appState.positionMode == .follow && !appState.accessibilityAuthorized {
            fallbackToFixedModeWithNotice()
        } else if appState.positionMode == .follow {
            startMonitoring()
        }

        bindState()
    }

    deinit {
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
        }
        idleTimer?.invalidate()
    }

    private func bindState() {
        appState.$positionMode
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] mode in
                self?.handlePositionModeChange(mode)
            }
            .store(in: &cancellables)

        appState.$autoHideDelay
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.idleTimer != nil else { return }
                self.resetIdleTimer()
            }
            .store(in: &cancellables)
    }

    private func handlePositionModeChange(_ mode: PositionMode) {
        switch mode {
        case .fixed:
            stopMonitoring()
            cancelIdleTimer()
            isManuallyHiddenInSession = false
            lastKeystrokeDate = nil

        case .follow:
            let trusted = FollowPositionLocator.isAccessibilityTrusted()
            appState.accessibilityAuthorized = trusted
            if !trusted {
                fallbackToFixedModeWithNotice()
                return
            }
            appState.followPermissionNotice = nil
            isManuallyHiddenInSession = false
            lastKeystrokeDate = nil
            startMonitoring()
        }
    }

    func recheckAccessibilityPermission() {
        let trusted = FollowPositionLocator.isAccessibilityTrusted()
        appState.accessibilityAuthorized = trusted
        if trusted {
            appState.followPermissionNotice = nil
            appState.positionMode = .follow
        } else {
            appState.followPermissionNotice = "尚未检测到「辅助功能」权限。请在系统设置中勾选「键谱」后再点击重新检测。"
        }
    }

    func setPaused(_ paused: Bool) {
        isPaused = paused
        if paused {
            cancelIdleTimer()
        }
    }

    func handleManualToggle(willBecomeVisible: Bool) {
        guard appState.positionMode == .follow else { return }
        if willBecomeVisible {
            isManuallyHiddenInSession = false
            cancelIdleTimer()
        } else {
            isManuallyHiddenInSession = true
            lastKeystrokeDate = Date()
            cancelIdleTimer()
        }
    }

    func handleInputSourceChanged(isAllowed: Bool) {
        isManuallyHiddenInSession = false
        lastKeystrokeDate = nil

        guard appState.positionMode == .follow else { return }
        if !isAllowed {
            cancelIdleTimer()
            if appState.isOverlayVisible {
                onAutoHide?()
            }
        }
    }

    // MARK: - Monitoring

    private func fallbackToFixedModeWithNotice() {
        stopMonitoring()
        cancelIdleTimer()
        appState.followPermissionNotice = "自动跟随模式需要「辅助功能」权限以感知打字节奏并定位输入框，已自动退回「固定」模式。授权后请重新切换到「跟随」。"
        if appState.positionMode != .fixed {
            appState.positionMode = .fixed
        }
    }

    private func startMonitoring() {
        guard globalMonitor == nil else { return }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            // Only extract modifier flags and keyCode — never read event.characters
            let modifiers = event.modifierFlags.intersection([.command, .control, .option])
            let keyCode = event.keyCode
            Task { @MainActor in
                self?.processKeyDown(keyCode: keyCode, hasCommandModifier: !modifiers.isEmpty)
            }
        }
    }

    private func stopMonitoring() {
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
            globalMonitor = nil
        }
    }

    private func processKeyDown(keyCode: UInt16, hasCommandModifier: Bool) {
        guard appState.positionMode == .follow,
              !isPaused,
              !appState.isAdjustingPosition,
              !appState.isSettingsOpen,
              !hasCommandModifier else {
            return
        }

        // Only trigger for Chinese / Wubi / allowed input sources
        guard isInputSourceAllowed?() == true else {
            return
        }

        let isLetter = Self.letterKeyCodes.contains(keyCode)
        let isContinuation = Self.continuationKeyCodes.contains(keyCode)
        guard isLetter || isContinuation else { return }

        let now = Date()

        if isManuallyHiddenInSession {
            if let last = lastKeystrokeDate, now.timeIntervalSince(last) >= appState.autoHideDelay {
                // Idle gap exceeded auto-hide delay -> start a fresh typing session
                isManuallyHiddenInSession = false
            } else {
                // Still within the suppressed session after manual hide
                lastKeystrokeDate = now
                return
            }
        }

        lastKeystrokeDate = now

        if isLetter {
            if !appState.isOverlayVisible {
                onAutoShow?()
            }
            resetIdleTimer()
        } else if isContinuation && appState.isOverlayVisible {
            resetIdleTimer()
        }
    }

    private func resetIdleTimer() {
        cancelIdleTimer()
        let delay = appState.autoHideDelay
        idleTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.idleTimer = nil
                if self.appState.positionMode == .follow,
                   !self.isPaused,
                   !self.appState.isAdjustingPosition,
                   !self.appState.isSettingsOpen,
                   self.appState.isOverlayVisible {
                    self.onAutoHide?()
                }
            }
        }
    }

    private func cancelIdleTimer() {
        idleTimer?.invalidate()
        idleTimer = nil
    }
}
