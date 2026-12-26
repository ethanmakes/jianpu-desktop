import AppKit
import Combine
import Foundation
import JianpuCore

/// Monitors typing cadence for automatic follow mode (both Beginner and Proficient styles).
/// Privacy guarantee: never inspects characters, never stores or transmits any keystrokes.
@MainActor
final class TypingFollowController {
    private let appState: AppState
    private var globalMonitor: Any?
    private var idleTimer: Timer?
    private var stallTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    private var isRecordingHotKey = false
    private var isSearchOpen = false
    private var isPaused: Bool { isRecordingHotKey || isSearchOpen }
    private var isManuallyHiddenInSession = false
    private var wasAutoShownByFollow = false
    private var wasAutoShownInProficientMode = false
    private var lastKeystrokeDate: Date?
    private var lastLocateCheckDate: Date = .distantPast

    var isInputSourceAllowed: (() -> Bool)?
    var onAutoShow: (() -> Void)?
    var onAutoHide: (() -> Void)?
    var onCheckScreenReposition: (() -> Void)?

    /// Virtual keyCodes for A–Z and ';' (used for 'ing' in Microsoft/Sogou/Ziguang).
    private static let letterKeyCodes: Set<UInt16> = [
        0, 1, 2, 3, 4, 5, 6, 7, 8, 9,
        11, 12, 13, 14, 15, 16, 17,
        31, 32, 34, 35, 37, 38, 40, 41, 45, 46
    ]

    /// Keys that commit or end a Chinese IME composition (Space, Return, Enter, 0–9, punctuation).
    /// Note: Escape (53) is handled separately for temporary dismissal in both Beginner and Proficient follow modes.
    private static let commitKeyCodes: Set<UInt16> = [
        18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29,
        30, 33, 36, 39, 43, 44, 47, 49, 76
    ]

    private static let escapeKeyCode: UInt16 = 53
    private static let backspaceKeyCode: UInt16 = 51
    private static let proficientFallbackHideDelay: TimeInterval = 10.0

    /// Continuation keys in beginner mode (keeps an active typing session alive).
    private static let beginnerContinuationKeyCodes: Set<UInt16> = commitKeyCodes.union([backspaceKeyCode])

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
        stallTimer?.invalidate()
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

        appState.$followStyle
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.handleFollowStyleChange()
            }
            .store(in: &cancellables)

        appState.$autoHideDelay
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.idleTimer != nil, self.appState.followStyle == .beginner else { return }
                self.resetIdleTimer()
            }
            .store(in: &cancellables)

        appState.$proficientPauseDelay
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, self.stallTimer != nil else { return }
                self.resetStallTimer()
            }
            .store(in: &cancellables)

        appState.$activeRecordingSlot
            .map { $0 != nil }
            .removeDuplicates()
            .sink { [weak self] isRecording in
                self?.setRecordingHotKey(isRecording)
            }
            .store(in: &cancellables)

        appState.$manualHideStopsFollow
            .removeDuplicates()
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                if !enabled && self.appState.isFollowStoppedByManualHide {
                    self.appState.isFollowStoppedByManualHide = false
                }
            }
            .store(in: &cancellables)
    }

    private func handlePositionModeChange(_ mode: PositionMode) {
        switch mode {
        case .fixed:
            stopMonitoring()
            resetSessionTimers()

        case .follow:
            let trusted = FollowPositionLocator.isAccessibilityTrusted()
            appState.accessibilityAuthorized = trusted
            if !trusted {
                fallbackToFixedModeWithNotice()
                return
            }
            appState.followPermissionNotice = nil
            if appState.isAdjustingPosition {
                appState.isAdjustingPosition = false
            }
            // Start follow mode from a clean hidden slate so a fixed-mode overlay doesn't linger stuck
            if appState.isOverlayVisible {
                onAutoHide?()
            }
            resetSessionTimers()
            startMonitoring()
        }
    }

    private func handleFollowStyleChange() {
        let shouldHide = wasAutoShownByFollow && appState.isOverlayVisible
        resetSessionTimers(preserveManualStop: true)
        if shouldHide {
            onAutoHide?()
        }
    }

    private func resetSessionTimers(preserveManualStop: Bool = false) {
        cancelIdleTimer()
        cancelStallTimer()
        isManuallyHiddenInSession = false
        if !preserveManualStop {
            appState.isFollowStoppedByManualHide = false
        }
        wasAutoShownByFollow = false
        wasAutoShownInProficientMode = false
        lastKeystrokeDate = nil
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

    func setRecordingHotKey(_ recording: Bool) {
        isRecordingHotKey = recording
        if isPaused {
            cancelIdleTimer()
            cancelStallTimer()
        } else {
            resumeIdleTimerIfNeeded()
        }
    }

    func setSearchOpen(_ open: Bool) {
        isSearchOpen = open
        if isPaused {
            cancelIdleTimer()
            cancelStallTimer()
        } else {
            resumeIdleTimerIfNeeded()
        }
    }

    private func resumeIdleTimerIfNeeded() {
        guard appState.positionMode == .follow,
              !isPaused,
              !appState.isAdjustingPosition,
              !appState.isFollowStoppedByManualHide,
              wasAutoShownByFollow,
              appState.isOverlayVisible else {
            return
        }
        switch appState.followStyle {
        case .beginner:
            resetIdleTimer()
        case .proficient:
            if wasAutoShownInProficientMode {
                scheduleProficientFallbackHideTimer()
            }
        }
    }

    func handleManualToggle(willBecomeVisible: Bool) {
        guard appState.positionMode == .follow else { return }
        cancelIdleTimer()
        cancelStallTimer()

        if willBecomeVisible {
            appState.isFollowStoppedByManualHide = false
            isManuallyHiddenInSession = false
            // Treat manually shown overlay in follow mode as part of the active follow lifecycle
            // so typing, commit, backspace, ESC, or idle timeout dismisses it normally.
            wasAutoShownByFollow = true
            switch appState.followStyle {
            case .beginner:
                wasAutoShownInProficientMode = false
                resetIdleTimer()
            case .proficient:
                wasAutoShownInProficientMode = true
                scheduleProficientFallbackHideTimer()
            }
        } else if appState.manualHideStopsFollow {
            wasAutoShownByFollow = false
            wasAutoShownInProficientMode = false
            appState.isFollowStoppedByManualHide = true
            isManuallyHiddenInSession = false
            lastKeystrokeDate = nil
        } else {
            wasAutoShownByFollow = false
            wasAutoShownInProficientMode = false
            appState.isFollowStoppedByManualHide = false
            isManuallyHiddenInSession = true
            lastKeystrokeDate = Date()
        }
    }

    func handleInputSourceChanged(isAllowed: Bool) {
        isManuallyHiddenInSession = false
        lastKeystrokeDate = nil
        cancelStallTimer()

        guard appState.positionMode == .follow else {
            wasAutoShownByFollow = false
            wasAutoShownInProficientMode = false
            return
        }

        if !isAllowed {
            cancelIdleTimer()
            wasAutoShownByFollow = false
            wasAutoShownInProficientMode = false
            if appState.isOverlayVisible {
                onAutoHide?()
            }
        } else if !appState.isOverlayVisible {
            wasAutoShownByFollow = false
            wasAutoShownInProficientMode = false
        }
        // When switching between two allowed Chinese input sources while the follow overlay is already visible,
        // intentionally keep wasAutoShownByFollow / wasAutoShownInProficientMode and active idle/fallback timers intact
        // so typing, commit, backspace, ESC, and fallback auto-hide continue to work properly.
    }

    // MARK: - Monitoring

    private func fallbackToFixedModeWithNotice() {
        stopMonitoring()
        resetSessionTimers()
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
              !appState.isFollowStoppedByManualHide,
              !appState.isAdjustingPosition,
              !hasCommandModifier else {
            return
        }

        // ESC temporarily dismisses a follow-popped overlay without disabling follow or changing any setting;
        // the next typing input triggers follow normally again.
        if keyCode == Self.escapeKeyCode {
            cancelStallTimer()
            if wasAutoShownByFollow && appState.isOverlayVisible {
                cancelIdleTimer()
                wasAutoShownByFollow = false
                wasAutoShownInProficientMode = false
                isManuallyHiddenInSession = false
                onAutoHide?()
            }
            return
        }

        // Only trigger for Chinese / Wubi / allowed input sources
        guard isInputSourceAllowed?() == true else {
            return
        }

        switch appState.followStyle {
        case .beginner:
            processBeginnerKeyDown(keyCode: keyCode)
        case .proficient:
            processProficientKeyDown(keyCode: keyCode)
        }
    }

    // MARK: - Beginner Mode (show on typing, hide on idle)

    private func processBeginnerKeyDown(keyCode: UInt16) {
        let isLetter = Self.letterKeyCodes.contains(keyCode)
        let isContinuation = Self.beginnerContinuationKeyCodes.contains(keyCode)
        guard isLetter || isContinuation else { return }

        let now = Date()

        if isManuallyHiddenInSession {
            if let last = lastKeystrokeDate, now.timeIntervalSince(last) >= appState.autoHideDelay {
                isManuallyHiddenInSession = false
            } else {
                lastKeystrokeDate = now
                return
            }
        }

        lastKeystrokeDate = now

        if isLetter {
            if !appState.isOverlayVisible {
                lastLocateCheckDate = now
                wasAutoShownByFollow = true
                onAutoShow?()
            } else if now.timeIntervalSince(lastLocateCheckDate) >= 1.0 {
                lastLocateCheckDate = now
                onCheckScreenReposition?()
            }
            resetIdleTimer()
        } else if isContinuation && appState.isOverlayVisible {
            resetIdleTimer()
        }
    }

    // MARK: - Proficient Mode (quiet while fluent, show on stall, hide on resume or commit)

    private func processProficientKeyDown(keyCode: UInt16) {
        let isLetter = Self.letterKeyCodes.contains(keyCode)
        let isCommit = Self.commitKeyCodes.contains(keyCode)
        let isBackspace = keyCode == Self.backspaceKeyCode
        guard isLetter || isCommit || isBackspace else { return }

        let now = Date()

        if isManuallyHiddenInSession {
            let clearThreshold = max(4.0, appState.proficientPauseDelay * 2.0)
            if let last = lastKeystrokeDate, now.timeIntervalSince(last) >= clearThreshold {
                isManuallyHiddenInSession = false
            } else {
                lastKeystrokeDate = now
                return
            }
        }

        lastKeystrokeDate = now

        if isCommit {
            // User committed candidate or ended composition -> cancel timers & hide auto-shown rescue overlay
            cancelStallTimer()
            cancelIdleTimer()
            if wasAutoShownInProficientMode && appState.isOverlayVisible {
                wasAutoShownByFollow = false
                wasAutoShownInProficientMode = false
                onAutoHide?()
            }
            return
        }

        if isLetter {
            // If overlay had popped up to rescue a stall, hide it immediately once user resumes typing
            if wasAutoShownInProficientMode && appState.isOverlayVisible {
                wasAutoShownByFollow = false
                wasAutoShownInProficientMode = false
                cancelIdleTimer()
                onAutoHide?()
            }
            // Start/reset stall countdown in case the user pauses again mid-syllable
            if !appState.isOverlayVisible || wasAutoShownInProficientMode {
                resetStallTimer()
            }
            return
        }

        if isBackspace {
            // Backspace never triggers appearance; in proficient mode it hides an auto-shown rescue overlay
            cancelStallTimer()
            cancelIdleTimer()
            if wasAutoShownInProficientMode && appState.isOverlayVisible {
                wasAutoShownByFollow = false
                wasAutoShownInProficientMode = false
                onAutoHide?()
            }
        }
    }

    // MARK: - Timers

    private func resetIdleTimer() {
        cancelIdleTimer()
        let delay = appState.autoHideDelay
        idleTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.idleTimer = nil
                if self.appState.positionMode == .follow,
                   self.appState.followStyle == .beginner,
                   !self.isPaused,
                   !self.appState.isAdjustingPosition,
                   self.appState.isOverlayVisible {
                    self.wasAutoShownByFollow = false
                    self.onAutoHide?()
                }
            }
        }
    }

    private func cancelIdleTimer() {
        idleTimer?.invalidate()
        idleTimer = nil
    }

    private func resetStallTimer() {
        cancelStallTimer()
        let delay = appState.proficientPauseDelay
        stallTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.stallTimer = nil
                guard self.appState.positionMode == .follow,
                      self.appState.followStyle == .proficient,
                      !self.isPaused,
                      !self.appState.isFollowStoppedByManualHide,
                      !self.isManuallyHiddenInSession,
                      !self.appState.isAdjustingPosition,
                      self.isInputSourceAllowed?() == true,
                      !self.appState.isOverlayVisible else {
                    return
                }
                self.wasAutoShownByFollow = true
                self.wasAutoShownInProficientMode = true
                self.onAutoShow?()
                self.scheduleProficientFallbackHideTimer()
            }
        }
    }

    private func scheduleProficientFallbackHideTimer() {
        cancelIdleTimer()
        let fallbackDelay = Self.proficientFallbackHideDelay
        idleTimer = Timer.scheduledTimer(withTimeInterval: fallbackDelay, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.idleTimer = nil
                if self.appState.positionMode == .follow,
                   self.appState.followStyle == .proficient,
                   self.wasAutoShownInProficientMode,
                   !self.isPaused,
                   !self.appState.isAdjustingPosition,
                   self.appState.isOverlayVisible {
                    self.wasAutoShownByFollow = false
                    self.wasAutoShownInProficientMode = false
                    self.onAutoHide?()
                }
            }
        }
    }

    private func cancelStallTimer() {
        stallTimer?.invalidate()
        stallTimer = nil
    }
}
