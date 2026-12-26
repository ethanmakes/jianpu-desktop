import AppKit
import JianpuCore

@MainActor
final class StatusBarController: NSObject, NSMenuDelegate {
    private let appState: AppState
    private let statusItem: NSStatusItem
    private let menu: NSMenu

    var onToggleOverlay: (() -> Void)?
    var onOpenSearch: (() -> Void)?
    var onOpenSettings: (() -> Void)?

    private let toggleOverlayItem = NSMenuItem()
    private let searchItem = NSMenuItem()
    private let adjustPositionItem = NSMenuItem()
    private let indexModeItem = NSMenuItem()
    private let keyboardModeItem = NSMenuItem()
    private let schemeInfoItem = NSMenuItem()
    private let settingsItem = NSMenuItem()
    private let aboutItem = NSMenuItem()
    private let quitItem = NSMenuItem()

    init(appState: AppState) {
        self.appState = appState
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.menu = NSMenu()
        super.init()

        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "keyboard", accessibilityDescription: "键谱")
            image?.isTemplate = true
            button.image = image
            button.toolTip = "键谱"
        }

        menu.delegate = self

        toggleOverlayItem.target = self
        toggleOverlayItem.action = #selector(handleToggleOverlay)

        searchItem.target = self
        searchItem.action = #selector(handleOpenSearch)

        adjustPositionItem.title = "调整位置"
        adjustPositionItem.target = self
        adjustPositionItem.action = #selector(handleToggleAdjustPosition)

        indexModeItem.title = "速查索引形态"
        indexModeItem.target = self
        indexModeItem.action = #selector(handleSelectIndexMode)

        keyboardModeItem.title = "键盘图形态"
        keyboardModeItem.target = self
        keyboardModeItem.action = #selector(handleSelectKeyboardMode)

        schemeInfoItem.isEnabled = false

        settingsItem.title = "设置…"
        settingsItem.keyEquivalent = ","
        settingsItem.target = self
        settingsItem.action = #selector(handleOpenSettings)

        aboutItem.title = "关于键谱"
        aboutItem.target = self
        aboutItem.action = #selector(handleOpenAbout)

        quitItem.title = "退出键谱"
        quitItem.keyEquivalent = "q"
        quitItem.target = self
        quitItem.action = #selector(handleQuit)

        menu.addItem(toggleOverlayItem)
        menu.addItem(searchItem)
        menu.addItem(adjustPositionItem)
        menu.addItem(.separator())
        menu.addItem(indexModeItem)
        menu.addItem(keyboardModeItem)
        menu.addItem(.separator())
        menu.addItem(schemeInfoItem)
        menu.addItem(settingsItem)
        menu.addItem(aboutItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let toggleBase: String
        if appState.isOverlayVisible {
            toggleBase = "隐藏悬浮窗"
        } else if appState.positionMode == .follow && appState.isFollowStoppedByManualHide {
            toggleBase = "显示悬浮窗（恢复跟随）"
        } else {
            toggleBase = "显示悬浮窗"
        }
        if let shortcut = appState.mainHotKey {
            toggleOverlayItem.title = "\(toggleBase)  \(shortcut.displayString)"
        } else {
            toggleOverlayItem.title = toggleBase
        }

        if let shortcut = appState.searchHotKey {
            searchItem.title = "搜索拼音…  \(shortcut.displayString)"
        } else {
            searchItem.title = "搜索拼音…"
        }

        if let shortcut = appState.adjustPositionHotKey {
            adjustPositionItem.title = "调整位置  \(shortcut.displayString)"
        } else {
            adjustPositionItem.title = "调整位置"
        }
        adjustPositionItem.state = appState.isAdjustingPosition ? .on : .off

        let isWubi = appState.currentScheme.isWubi
        indexModeItem.isEnabled = !isWubi
        keyboardModeItem.isEnabled = !isWubi
        indexModeItem.state = (!isWubi && appState.displayMode == .index) ? .on : .off
        keyboardModeItem.state = (!isWubi && appState.displayMode == .keyboard) ? .on : .off

        schemeInfoItem.title = "当前方案：\(appState.currentScheme.name)"
    }

    @objc private func handleSelectIndexMode() {
        appState.displayMode = .index
    }

    @objc private func handleSelectKeyboardMode() {
        appState.displayMode = .keyboard
    }

    @objc private func handleToggleOverlay() {
        onToggleOverlay?()
    }

    @objc private func handleOpenSearch() {
        onOpenSearch?()
    }

    @objc private func handleToggleAdjustPosition() {
        appState.isAdjustingPosition.toggle()
        if appState.isAdjustingPosition && !appState.isOverlayVisible {
            appState.isOverlayVisible = true
        }
    }

    @objc private func handleOpenSettings() {
        onOpenSettings?()
    }

    @objc private func handleOpenAbout() {
        NSApp.activate(ignoringOtherApps: true)
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func handleQuit() {
        NSApp.terminate(nil)
    }
}
