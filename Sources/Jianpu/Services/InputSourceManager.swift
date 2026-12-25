import Carbon
import Combine
import Foundation

struct KeyboardInputSourceItem: Identifiable, Equatable {
    let id: String
    let name: String
    let isASCIICapable: Bool
    let isChineseLike: Bool
}

@MainActor
final class InputSourceManager: ObservableObject {
    private let appState: AppState
    @Published private(set) var availableSources: [KeyboardInputSourceItem] = []
    @Published private(set) var currentSourceID: String = ""

    private var wasHiddenByInputSource = false
    private var isSuppressedForSearch = false
    private var observers: [NSObjectProtocol] = []
    private var cancellables = Set<AnyCancellable>()

    var onInputSourceChanged: ((Bool) -> Void)?

    init(appState: AppState) {
        self.appState = appState
        refreshAvailableSources()
        seedDefaultEnabledSourcesIfNeeded()
        currentSourceID = Self.currentInputSourceID() ?? ""
        startObserving()

        appState.$followInputSource
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                if !enabled {
                    self.wasHiddenByInputSource = false
                } else {
                    self.evaluateCurrentInputSource()
                }
            }
            .store(in: &cancellables)
    }

    deinit {
        let center = DistributedNotificationCenter.default()
        for obs in observers {
            center.removeObserver(obs)
        }
    }

    func setSuppressedForSearch(_ suppressed: Bool) {
        isSuppressedForSearch = suppressed
    }

    func userDidManuallyToggleOverlay() {
        wasHiddenByInputSource = false
        appState.isOverlayVisible.toggle()
    }

    func refreshAvailableSources() {
        let filter: [CFString: Any] = [
            kTISPropertyInputSourceCategory: kTISCategoryKeyboardInputSource as Any,
            kTISPropertyInputSourceIsSelectCapable: true,
        ]
        guard let list = TISCreateInputSourceList(filter as CFDictionary, false)?.takeRetainedValue() as? [TISInputSource] else {
            availableSources = []
            return
        }

        var items: [KeyboardInputSourceItem] = []
        var seen = Set<String>()

        for source in list {
            guard let id = Self.stringProperty(source, kTISPropertyInputSourceID),
                  !seen.contains(id) else { continue }
            seen.insert(id)

            let name = Self.stringProperty(source, kTISPropertyLocalizedName) ?? id
            let ascii = Self.boolProperty(source, kTISPropertyInputSourceIsASCIICapable)
            let langs = Self.stringArrayProperty(source, kTISPropertyInputSourceLanguages)
            let lowerID = id.lowercased()
            let isChinese = langs.contains(where: { $0.hasPrefix("zh") })
                || lowerID.contains("pinyin")
                || lowerID.contains("shuangpin")
                || lowerID.contains("wubi")
                || lowerID.contains("rime")
                || lowerID.contains("squirrel")
                || lowerID.contains("sogou")
                || lowerID.contains("baidu")
                || lowerID.contains("wechat")
                || lowerID.contains("scim")
                || lowerID.contains("tcim")
                || !ascii

            items.append(
                KeyboardInputSourceItem(
                    id: id,
                    name: name,
                    isASCIICapable: ascii,
                    isChineseLike: isChinese
                )
            )
        }

        availableSources = items
    }

    private func seedDefaultEnabledSourcesIfNeeded() {
        guard !appState.hasConfiguredInputSources else { return }
        let chineseIDs = availableSources.filter { $0.isChineseLike }.map(\.id)
        if !chineseIDs.isEmpty {
            appState.enabledInputSourceIDs = Set(chineseIDs)
        }
    }

    private func startObserving() {
        let center = DistributedNotificationCenter.default()

        let selectedObs = center.addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.evaluateCurrentInputSource()
            }
        }

        let enabledObs = center.addObserver(
            forName: NSNotification.Name(kTISNotifyEnabledKeyboardInputSourcesChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.refreshAvailableSources()
            }
        }

        observers = [selectedObs, enabledObs]
    }

    func isCurrentInputSourceAllowed() -> Bool {
        let current = Self.currentInputSourceID() ?? currentSourceID
        return isInputSourceAllowed(current)
    }

    private func evaluateCurrentInputSource() {
        let newID = Self.currentInputSourceID() ?? ""
        currentSourceID = newID

        guard !isSuppressedForSearch else { return }

        let allowed = isInputSourceAllowed(newID)
        onInputSourceChanged?(allowed)

        // In follow mode, TypingFollowController owns auto-hide on ABC and re-showing only on next typing
        if appState.positionMode == .follow {
            wasHiddenByInputSource = false
            return
        }

        guard appState.followInputSource else { return }

        if !allowed {
            if appState.isOverlayVisible {
                wasHiddenByInputSource = true
                appState.isOverlayVisible = false
            }
        } else {
            if wasHiddenByInputSource {
                wasHiddenByInputSource = false
                appState.isOverlayVisible = true
            }
        }
    }

    private func isInputSourceAllowed(_ id: String) -> Bool {
        if appState.hasConfiguredInputSources {
            return appState.enabledInputSourceIDs.contains(id)
        }
        // Fallback heuristic if no sources were configured yet: hide on pure ABC/US layouts
        if let item = availableSources.first(where: { $0.id == id }) {
            return item.isChineseLike
        }
        let lower = id.lowercased()
        if lower.contains("keylayout.abc") || lower.contains("keylayout.us") {
            return false
        }
        return true
    }

    // MARK: - Search ASCII Input Mode Helpers

    func captureCurrentInputSource() -> TISInputSource? {
        TISCopyCurrentKeyboardInputSource()?.takeRetainedValue()
    }

    func switchToASCIICapableInputSource() {
        guard let asciiSource = TISCopyCurrentASCIICapableKeyboardInputSource()?.takeRetainedValue() else {
            return
        }
        TISSelectInputSource(asciiSource)
    }

    func restoreInputSource(_ source: TISInputSource?) {
        guard let source else { return }
        TISSelectInputSource(source)
    }

    // MARK: - TIS Property Helpers

    private static func currentInputSourceID() -> String? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else {
            return nil
        }
        return stringProperty(source, kTISPropertyInputSourceID)
    }

    private static func stringProperty(_ source: TISInputSource, _ key: CFString) -> String? {
        guard let raw = TISGetInputSourceProperty(source, key) else { return nil }
        return Unmanaged<CFString>.fromOpaque(raw).takeUnretainedValue() as String
    }

    private static func boolProperty(_ source: TISInputSource, _ key: CFString) -> Bool {
        guard let raw = TISGetInputSourceProperty(source, key) else { return false }
        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(raw).takeUnretainedValue())
    }

    private static func stringArrayProperty(_ source: TISInputSource, _ key: CFString) -> [String] {
        guard let raw = TISGetInputSourceProperty(source, key) else { return [] }
        return (Unmanaged<CFArray>.fromOpaque(raw).takeUnretainedValue() as? [String]) ?? []
    }
}
