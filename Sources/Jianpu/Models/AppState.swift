import AppKit
import Combine
import JianpuCore
import ServiceManagement

@MainActor
final class AppState: ObservableObject {
    private enum Keys {
        static let schemeID = "jianpu.schemeID"
        static let displayMode = "jianpu.displayMode"
        static let sortMode = "jianpu.sortMode"
        static let themeSelection = "jianpu.themeSelection"
        static let opacity = "jianpu.opacity"
        static let hotkeysEnabled = "jianpu.hotkeysEnabled"
        static let mainHotKey = "jianpu.mainHotKey"
        static let searchHotKey = "jianpu.searchHotKey"
        static let adjustPositionHotKey = "jianpu.adjustPositionHotKey"
        static let hasCompletedOnboarding = "jianpu.hasCompletedOnboarding"
        static let hasSavedOrigin = "jianpu.hasSavedOrigin"
        static let originX = "jianpu.originX"
        static let originY = "jianpu.originY"
        static let hasSavedWubiOrigin = "jianpu.hasSavedWubiOrigin"
        static let wubiOriginX = "jianpu.wubiOriginX"
        static let wubiOriginY = "jianpu.wubiOriginY"
        static let indexFrame = "jianpu.indexFrame"
        static let keyboardFrame = "jianpu.keyboardFrame"
        static let followInputSource = "jianpu.followInputSource"
        static let enabledInputSourceIDs = "jianpu.enabledInputSourceIDs"
        static let knownInputSourceIDs = "jianpu.knownInputSourceIDs"
        static let hasConfiguredInputSources = "jianpu.hasConfiguredInputSources"
        static let positionMode = "jianpu.positionMode"
        static let followStyle = "jianpu.followStyle"
        static let manualHideStopsFollow = "jianpu.manualHideStopsFollow"
        static let autoHideDelay = "jianpu.autoHideDelay"
        static let proficientPauseDelay = "jianpu.proficientPauseDelay"
        static let followVerticalOffset = "jianpu.followVerticalOffset"
    }

    private let defaults: UserDefaults
    let repository: SchemeRepository
    let engine: ShuangpinEngine

    @Published var schemeID: String {
        didSet { defaults.set(schemeID, forKey: Keys.schemeID) }
    }

    @Published var displayMode: DisplayMode {
        didSet { defaults.set(displayMode.rawValue, forKey: Keys.displayMode) }
    }

    @Published var sortMode: SortMode {
        didSet { defaults.set(sortMode.rawValue, forKey: Keys.sortMode) }
    }

    @Published var themeSelection: ThemeSelection {
        didSet { defaults.set(themeSelection.rawValue, forKey: Keys.themeSelection) }
    }

    @Published var opacity: Double {
        didSet {
            let clamped = min(max(opacity, 0.1), 1.0)
            defaults.set(clamped, forKey: Keys.opacity)
            if clamped != opacity {
                opacity = clamped
            }
        }
    }

    @Published var hotkeysEnabled: Bool {
        didSet { defaults.set(hotkeysEnabled, forKey: Keys.hotkeysEnabled) }
    }

    @Published var mainHotKey: HotKeyShortcut? {
        didSet { saveHotKey(mainHotKey, forKey: Keys.mainHotKey) }
    }

    @Published var searchHotKey: HotKeyShortcut? {
        didSet { saveHotKey(searchHotKey, forKey: Keys.searchHotKey) }
    }

    @Published var adjustPositionHotKey: HotKeyShortcut? {
        didSet { saveHotKey(adjustPositionHotKey, forKey: Keys.adjustPositionHotKey) }
    }

    @Published var hasCompletedOnboarding: Bool {
        didSet { defaults.set(hasCompletedOnboarding, forKey: Keys.hasCompletedOnboarding) }
    }

    @Published var savedOrigin: CGPoint? {
        didSet {
            if let point = savedOrigin {
                defaults.set(true, forKey: Keys.hasSavedOrigin)
                defaults.set(Double(point.x), forKey: Keys.originX)
                defaults.set(Double(point.y), forKey: Keys.originY)
            } else {
                defaults.set(false, forKey: Keys.hasSavedOrigin)
            }
        }
    }

    @Published var wubiOrigin: CGPoint? {
        didSet {
            if let point = wubiOrigin {
                defaults.set(true, forKey: Keys.hasSavedWubiOrigin)
                defaults.set(Double(point.x), forKey: Keys.wubiOriginX)
                defaults.set(Double(point.y), forKey: Keys.wubiOriginY)
            } else {
                defaults.set(false, forKey: Keys.hasSavedWubiOrigin)
            }
        }
    }

    @Published var indexFrame: CGRect? {
        didSet { saveFrame(indexFrame, forKey: Keys.indexFrame) }
    }

    @Published var keyboardFrame: CGRect? {
        didSet { saveFrame(keyboardFrame, forKey: Keys.keyboardFrame) }
    }

    func savedFrame(for mode: DisplayMode) -> CGRect? {
        switch mode {
        case .index: return indexFrame
        case .keyboard: return keyboardFrame
        }
    }

    func setSavedFrame(_ frame: CGRect, for mode: DisplayMode) {
        switch mode {
        case .index:
            indexFrame = frame
            savedOrigin = frame.origin
        case .keyboard:
            keyboardFrame = frame
        }
    }

    @Published var followInputSource: Bool {
        didSet { defaults.set(followInputSource, forKey: Keys.followInputSource) }
    }

    @Published var positionMode: PositionMode {
        didSet { defaults.set(positionMode.rawValue, forKey: Keys.positionMode) }
    }

    @Published var followStyle: FollowStyle {
        didSet { defaults.set(followStyle.rawValue, forKey: Keys.followStyle) }
    }

    /// When enabled, manually hiding the overlay in follow mode stops automatic follow until manually shown again.
    @Published var manualHideStopsFollow: Bool {
        didSet { defaults.set(manualHideStopsFollow, forKey: Keys.manualHideStopsFollow) }
    }

    /// Idle timeout (seconds) before overlay auto-hides in beginner follow mode (1.0...15.0, default 4.0)
    @Published var autoHideDelay: Double {
        didSet {
            let clamped = min(max(autoHideDelay, 1.0), 15.0)
            defaults.set(clamped, forKey: Keys.autoHideDelay)
            if clamped != autoHideDelay {
                autoHideDelay = clamped
            }
        }
    }

    /// Stall pause threshold (seconds) before overlay appears in proficient follow mode (0.5...5.0, default 1.5)
    @Published var proficientPauseDelay: Double {
        didSet {
            let clamped = min(max(proficientPauseDelay, 0.5), 5.0)
            defaults.set(clamped, forKey: Keys.proficientPauseDelay)
            if clamped != proficientPauseDelay {
                proficientPauseDelay = clamped
            }
        }
    }

    /// Upward vertical offset (pt) above input box to avoid IME candidate bar (40...160, default 60)
    @Published var followVerticalOffset: Double {
        didSet {
            let clamped = min(max(followVerticalOffset, 40.0), 160.0)
            defaults.set(clamped, forKey: Keys.followVerticalOffset)
            if clamped != followVerticalOffset {
                followVerticalOffset = clamped
            }
        }
    }

    @Published var enabledInputSourceIDs: Set<String> {
        didSet {
            defaults.set(Array(enabledInputSourceIDs).sorted(), forKey: Keys.enabledInputSourceIDs)
            defaults.set(true, forKey: Keys.hasConfiguredInputSources)
        }
    }

    var knownInputSourceIDs: Set<String> {
        didSet {
            defaults.set(Array(knownInputSourceIDs).sorted(), forKey: Keys.knownInputSourceIDs)
        }
    }

    var hasConfiguredInputSources: Bool {
        defaults.bool(forKey: Keys.hasConfiguredInputSources)
    }

    // Runtime-only state
    @Published var isOverlayVisible: Bool = false
    @Published var isAdjustingPosition: Bool = false
    @Published var isSettingsOpen: Bool = false
    @Published var systemIsDark: Bool = false
    @Published var launchAtLoginError: String?
    @Published var accessibilityAuthorized: Bool = false
    @Published var followPermissionNotice: String?
    @Published var activeRecordingSlot: HotKeySlot? = nil
    @Published var isFollowStoppedByManualHide: Bool = false

    var isOverlayInteractive: Bool {
        isAdjustingPosition
    }

    var currentScheme: AnyScheme {
        repository.scheme(id: schemeID)
    }

    var resolvedTheme: ThemePalette {
        ThemePalette.resolve(themeSelection, systemIsDark: systemIsDark)
    }

    var launchAtLogin: Bool {
        SMAppService.mainApp.status == .enabled
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        launchAtLoginError = nil
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            objectWillChange.send()
        } catch {
            launchAtLoginError = "设置开机自启失败：\(error.localizedDescription)"
            objectWillChange.send()
        }
    }

    init(
        defaults: UserDefaults = .standard,
        repository: SchemeRepository = .shared,
        engine: ShuangpinEngine = .shared
    ) {
        self.defaults = defaults
        self.repository = repository
        self.engine = engine

        self.schemeID = defaults.string(forKey: Keys.schemeID) ?? SchemeRepository.defaultSchemeID
        if let rawMode = defaults.string(forKey: Keys.displayMode),
           let parsedMode = DisplayMode(rawValue: rawMode) {
            self.displayMode = parsedMode
        } else {
            self.displayMode = .index
        }
        if let rawSort = defaults.string(forKey: Keys.sortMode),
           let parsedSort = SortMode(rawValue: rawSort) {
            self.sortMode = parsedSort
        } else {
            self.sortMode = .dictionary
        }

        if let rawTheme = defaults.string(forKey: Keys.themeSelection),
           let parsedTheme = ThemeSelection(rawValue: rawTheme) {
            self.themeSelection = parsedTheme
        } else {
            self.themeSelection = .system
        }

        if defaults.object(forKey: Keys.opacity) != nil {
            self.opacity = min(max(defaults.double(forKey: Keys.opacity), 0.1), 1.0)
        } else {
            self.opacity = 0.88
        }

        if defaults.object(forKey: Keys.hotkeysEnabled) != nil {
            self.hotkeysEnabled = defaults.bool(forKey: Keys.hotkeysEnabled)
        } else {
            self.hotkeysEnabled = true
        }

        self.mainHotKey = Self.loadHotKey(from: defaults, forKey: Keys.mainHotKey)
        self.searchHotKey = Self.loadHotKey(from: defaults, forKey: Keys.searchHotKey)
        self.adjustPositionHotKey = Self.loadHotKey(from: defaults, forKey: Keys.adjustPositionHotKey)
        self.hasCompletedOnboarding = defaults.bool(forKey: Keys.hasCompletedOnboarding)

        if defaults.bool(forKey: Keys.hasSavedOrigin) {
            self.savedOrigin = CGPoint(
                x: defaults.double(forKey: Keys.originX),
                y: defaults.double(forKey: Keys.originY)
            )
        } else {
            self.savedOrigin = nil
        }

        if defaults.bool(forKey: Keys.hasSavedWubiOrigin) {
            self.wubiOrigin = CGPoint(
                x: defaults.double(forKey: Keys.wubiOriginX),
                y: defaults.double(forKey: Keys.wubiOriginY)
            )
        } else {
            self.wubiOrigin = nil
        }

        self.indexFrame = Self.loadFrame(from: defaults, forKey: Keys.indexFrame)
        self.keyboardFrame = Self.loadFrame(from: defaults, forKey: Keys.keyboardFrame)

        if defaults.object(forKey: Keys.followInputSource) != nil {
            self.followInputSource = defaults.bool(forKey: Keys.followInputSource)
        } else {
            self.followInputSource = true
        }

        if let rawPosMode = defaults.string(forKey: Keys.positionMode),
           let parsedPosMode = PositionMode(rawValue: rawPosMode) {
            self.positionMode = parsedPosMode
        } else {
            self.positionMode = .fixed
        }

        if let rawStyle = defaults.string(forKey: Keys.followStyle),
           let parsedStyle = FollowStyle(rawValue: rawStyle) {
            self.followStyle = parsedStyle
        } else {
            self.followStyle = .beginner
        }

        self.manualHideStopsFollow = defaults.bool(forKey: Keys.manualHideStopsFollow)

        if defaults.object(forKey: Keys.autoHideDelay) != nil {
            self.autoHideDelay = min(max(defaults.double(forKey: Keys.autoHideDelay), 1.0), 15.0)
        } else {
            self.autoHideDelay = 4.0
        }

        if defaults.object(forKey: Keys.proficientPauseDelay) != nil {
            self.proficientPauseDelay = min(max(defaults.double(forKey: Keys.proficientPauseDelay), 0.5), 5.0)
        } else {
            self.proficientPauseDelay = 1.5
        }

        if defaults.object(forKey: Keys.followVerticalOffset) != nil {
            self.followVerticalOffset = min(max(defaults.double(forKey: Keys.followVerticalOffset), 40.0), 160.0)
        } else {
            self.followVerticalOffset = 60.0
        }

        if let savedIDs = defaults.stringArray(forKey: Keys.enabledInputSourceIDs) {
            self.enabledInputSourceIDs = Set(savedIDs)
        } else {
            self.enabledInputSourceIDs = []
        }

        if let savedKnown = defaults.stringArray(forKey: Keys.knownInputSourceIDs) {
            self.knownInputSourceIDs = Set(savedKnown)
        } else {
            self.knownInputSourceIDs = []
        }

        self.systemIsDark = Self.detectSystemDark()
    }

    func refreshSystemAppearance() {
        let dark = Self.detectSystemDark()
        if dark != systemIsDark {
            systemIsDark = dark
        }
    }

    private static func detectSystemDark() -> Bool {
        let appearance = NSApp.effectiveAppearance
        return appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private func saveHotKey(_ shortcut: HotKeyShortcut?, forKey key: String) {
        if let shortcut, let data = try? JSONEncoder().encode(shortcut) {
            defaults.set(data, forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func loadHotKey(from defaults: UserDefaults, forKey key: String) -> HotKeyShortcut? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(HotKeyShortcut.self, from: data)
    }

    private func saveFrame(_ frame: CGRect?, forKey key: String) {
        if let frame {
            defaults.set(NSStringFromRect(frame), forKey: key)
        } else {
            defaults.removeObject(forKey: key)
        }
    }

    private static func loadFrame(from defaults: UserDefaults, forKey key: String) -> CGRect? {
        guard let str = defaults.string(forKey: key) else { return nil }
        let rect = NSRectFromString(str)
        return rect.size.width > 0 && rect.size.height > 0 ? rect : nil
    }
}
