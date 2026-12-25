import Carbon
import Combine
import Foundation
import JianpuCore

@MainActor
final class HotKeyManager {
    private static let signature: OSType = 0x4A4E5055 // 'JNPU'
    private static let mainHotKeyID: UInt32 = 1
    private static let searchHotKeyID: UInt32 = 2
    private static let adjustPositionHotKeyID: UInt32 = 3

    private let appState: AppState
    private var eventHandlerRef: EventHandlerRef?
    private var mainHotKeyRef: EventHotKeyRef?
    private var searchHotKeyRef: EventHotKeyRef?
    private var adjustPositionHotKeyRef: EventHotKeyRef?
    private var cancellables = Set<AnyCancellable>()
    private var isSuspendedForRecording = false

    var onMainHotKey: (() -> Void)?
    var onSearchHotKey: (() -> Void)?
    var onAdjustPositionHotKey: (() -> Void)?

    init(appState: AppState) {
        self.appState = appState
        installHandler()
        bindState()
        reregisterAll()
    }

    deinit {
        if let ref = mainHotKeyRef { UnregisterEventHotKey(ref) }
        if let ref = searchHotKeyRef { UnregisterEventHotKey(ref) }
        if let ref = adjustPositionHotKeyRef { UnregisterEventHotKey(ref) }
        if let handler = eventHandlerRef { RemoveEventHandler(handler) }
    }

    func setSuspendedForRecording(_ suspended: Bool) {
        guard isSuspendedForRecording != suspended else { return }
        isSuspendedForRecording = suspended
        reregisterAll()
    }

    private func bindState() {
        appState.$hotkeysEnabled
            .combineLatest(appState.$mainHotKey, appState.$searchHotKey, appState.$adjustPositionHotKey)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _, _, _ in
                self?.reregisterAll()
            }
            .store(in: &cancellables)

        appState.$activeRecordingSlot
            .map { $0 != nil }
            .removeDuplicates()
            .sink { [weak self] isRecording in
                self?.setSuspendedForRecording(isRecording)
            }
            .store(in: &cancellables)
    }

    private func installHandler() {
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let callback: EventHandlerUPP = { _, event, userData in
            guard let event, let userData else { return noErr }
            var hotKeyID = EventHotKeyID()
            let status = GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            guard status == noErr, hotKeyID.signature == HotKeyManager.signature else {
                return noErr
            }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            let id = hotKeyID.id
            Task { @MainActor in
                manager.handlePressed(id: id)
            }
            return noErr
        }

        InstallEventHandler(
            GetApplicationEventTarget(),
            callback,
            1,
            &eventType,
            selfPtr,
            &eventHandlerRef
        )
    }

    private func handlePressed(id: UInt32) {
        guard appState.hotkeysEnabled, !isSuspendedForRecording else { return }
        switch id {
        case Self.mainHotKeyID:
            onMainHotKey?()
        case Self.searchHotKeyID:
            onSearchHotKey?()
        case Self.adjustPositionHotKeyID:
            onAdjustPositionHotKey?()
        default:
            break
        }
    }

    func reregisterAll() {
        if let ref = mainHotKeyRef {
            UnregisterEventHotKey(ref)
            mainHotKeyRef = nil
        }
        if let ref = searchHotKeyRef {
            UnregisterEventHotKey(ref)
            searchHotKeyRef = nil
        }
        if let ref = adjustPositionHotKeyRef {
            UnregisterEventHotKey(ref)
            adjustPositionHotKeyRef = nil
        }

        guard appState.hotkeysEnabled, !isSuspendedForRecording else { return }

        if let main = appState.mainHotKey {
            let hkID = EventHotKeyID(signature: Self.signature, id: Self.mainHotKeyID)
            RegisterEventHotKey(
                main.keyCode,
                main.modifiers,
                hkID,
                GetApplicationEventTarget(),
                0,
                &mainHotKeyRef
            )
        }

        if let search = appState.searchHotKey {
            let hkID = EventHotKeyID(signature: Self.signature, id: Self.searchHotKeyID)
            RegisterEventHotKey(
                search.keyCode,
                search.modifiers,
                hkID,
                GetApplicationEventTarget(),
                0,
                &searchHotKeyRef
            )
        }

        if let adjust = appState.adjustPositionHotKey {
            let hkID = EventHotKeyID(signature: Self.signature, id: Self.adjustPositionHotKeyID)
            RegisterEventHotKey(
                adjust.keyCode,
                adjust.modifiers,
                hkID,
                GetApplicationEventTarget(),
                0,
                &adjustPositionHotKeyRef
            )
        }
    }
}
