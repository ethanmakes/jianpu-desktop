import JianpuCore
import SwiftUI

struct SettingsView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var inputSourceManager: InputSourceManager
    var onOpenAccessibilitySettings: () -> Void = {}
    var onRecheckAccessibility: () -> Void = {}

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                schemeSection
                followModeSection
                appearanceSection
                hotkeySection
                inputSourceSection
                systemSection
            }
            .padding(20)
        }
        .frame(width: 480, height: 640)
    }

    private var schemeSection: some View {
        SettingsGroupBox(title: "输入方案") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("方案预设")
                        .frame(width: 90, alignment: .leading)
                    Picker("", selection: $appState.schemeID) {
                        ForEach(appState.repository.allSchemes) { scheme in
                            Text(scheme.name).tag(scheme.id)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }

                HStack {
                    Text("悬浮窗形态")
                        .frame(width: 90, alignment: .leading)
                    Picker("", selection: $appState.displayMode) {
                        ForEach(DisplayMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(appState.currentScheme.isWubi)
                }

                HStack {
                    Text("韵母排序")
                        .frame(width: 90, alignment: .leading)
                    Picker("", selection: $appState.sortMode) {
                        ForEach(SortMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .disabled(appState.currentScheme.isWubi || appState.displayMode == .keyboard)
                }

                if appState.currentScheme.isWubi {
                    Text("五笔 86 模式固定显示 25 键字根图。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.leading, 94)
                }
            }
        }
    }

    private var followModeSection: some View {
        SettingsGroupBox(title: "显示模式（固定 / 自动跟随）") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("位置模式")
                        .frame(width: 90, alignment: .leading)
                    Picker("", selection: $appState.positionMode) {
                        ForEach(PositionMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                if appState.positionMode == .follow {
                    HStack {
                        Text("跟随风格")
                            .frame(width: 90, alignment: .leading)
                        Picker("", selection: $appState.followStyle) {
                            ForEach(FollowStyle.allCases) { style in
                                Text(style.label).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    if appState.followStyle == .beginner {
                        HStack {
                            Text("停打消失")
                                .frame(width: 90, alignment: .leading)
                            Slider(value: $appState.autoHideDelay, in: 1.0...15.0, step: 0.5)
                            Text(String(format: "%.1f 秒", appState.autoHideDelay))
                                .font(.system(.body, design: .monospaced))
                                .frame(width: 56, alignment: .trailing)
                        }
                    } else {
                        HStack {
                            Text("停顿触发")
                                .frame(width: 90, alignment: .leading)
                            Slider(value: $appState.proficientPauseDelay, in: 0.5...5.0, step: 0.1)
                            Text(String(format: "%.1f 秒", appState.proficientPauseDelay))
                                .font(.system(.body, design: .monospaced))
                                .frame(width: 56, alignment: .trailing)
                        }
                    }

                    HStack {
                        Text("向上偏移")
                            .frame(width: 90, alignment: .leading)
                        Slider(value: $appState.followVerticalOffset, in: 40.0...160.0, step: 5.0)
                        Text("\(Int(round(appState.followVerticalOffset))) pt")
                            .font(.system(.body, design: .monospaced))
                            .frame(width: 56, alignment: .trailing)
                    }

                    Toggle("手动隐藏，停止跟随（手动显示后恢复）", isOn: $appState.manualHideStopsFollow)

                    Text(
                        appState.followStyle == .beginner
                            ? "新手模式：中文输入一打字就出现，停打或切英文 ABC 自动隐藏；弹出时按 Esc 可临时收起，下次打字正常再弹。"
                            : "熟练模式：平时不打扰，打字中途停顿超过阈值才出现救场，恢复打字、上屏或按 Esc 后自动消失，下次打字正常再弹。"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } else {
                    Text("固定模式：免辅助功能权限，按主快捷键在记忆位置显隐悬浮窗。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                if let notice = appState.followPermissionNotice {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(notice)
                            .font(.caption)
                            .foregroundStyle(.orange)
                        HStack(spacing: 10) {
                            Button("打开辅助功能设置") {
                                onOpenAccessibilitySettings()
                            }
                            .controlSize(.small)
                            Button("我已授权，重新检测") {
                                onRecheckAccessibility()
                            }
                            .controlSize(.small)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
        }
    }

    private var appearanceSection: some View {
        SettingsGroupBox(title: "外观与透明度") {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("皮肤")
                        .frame(width: 90, alignment: .leading)
                    Picker("", selection: $appState.themeSelection) {
                        ForEach(ThemeSelection.allCases) { item in
                            Text(item.displayName).tag(item)
                        }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }

                HStack {
                    Text("背景透明度")
                        .frame(width: 90, alignment: .leading)
                    Slider(value: $appState.opacity, in: 0.1...1.0, step: 0.01)
                    Text("\(Int(round(appState.opacity * 100)))%")
                        .font(.system(.body, design: .monospaced))
                        .frame(width: 44, alignment: .trailing)
                }

                Text("仅调节背景色或毛玻璃层透明度，文字始终保持清晰不透明。打开设置期间可直接拖动悬浮窗调整位置。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var hotkeySection: some View {
        SettingsGroupBox(title: "全局快捷键") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("启用全局快捷键（停用后快捷键不触发）", isOn: $appState.hotkeysEnabled)

                HStack(alignment: .top) {
                    Text("显隐悬浮窗")
                        .frame(width: 90, alignment: .leading)
                        .padding(.top, 5)
                    HotKeyRecorderView(
                        slot: .main,
                        activeSlot: $appState.activeRecordingSlot,
                        shortcut: $appState.mainHotKey,
                        placeholder: "点击录制主快捷键",
                        conflictingShortcuts: [appState.searchHotKey, appState.adjustPositionHotKey].compactMap { $0 },
                        allowClear: true
                    )
                    Spacer(minLength: 0)
                }

                HStack(alignment: .top) {
                    Text("搜索拼音")
                        .frame(width: 90, alignment: .leading)
                        .padding(.top, 5)
                    HotKeyRecorderView(
                        slot: .search,
                        activeSlot: $appState.activeRecordingSlot,
                        shortcut: $appState.searchHotKey,
                        placeholder: "选填，点击录制",
                        conflictingShortcuts: [appState.mainHotKey, appState.adjustPositionHotKey].compactMap { $0 },
                        allowClear: true
                    )
                    Spacer(minLength: 0)
                }

                HStack(alignment: .top) {
                    Text("调整位置")
                        .frame(width: 90, alignment: .leading)
                        .padding(.top, 5)
                    HotKeyRecorderView(
                        slot: .adjustPosition,
                        activeSlot: $appState.activeRecordingSlot,
                        shortcut: $appState.adjustPositionHotKey,
                        placeholder: "选填，按一下拖动再按穿透",
                        conflictingShortcuts: [appState.mainHotKey, appState.searchHotKey].compactMap { $0 },
                        allowClear: true
                    )
                    Spacer(minLength: 0)
                }

                Text("使用系统原生热键接口，无需辅助功能权限。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var inputSourceSection: some View {
        SettingsGroupBox(title: "输入法联动") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("随输入法自动显隐（切英文 ABC 自动隐藏，切回中文恢复）", isOn: $appState.followInputSource)

                if appState.followInputSource || appState.positionMode == .follow {
                    Divider()

                    if !appState.followInputSource && appState.positionMode == .follow {
                        Text("该开关关闭时，跟随模式仅排除纯英文 ABC / US；开启开关后按下方勾选精确过滤触发输入源。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Text(appState.positionMode == .follow ? "触发跟随显示的输入源：" : "在以下输入源下显示悬浮窗：")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("刷新列表") {
                            inputSourceManager.refreshAvailableSources()
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }

                    if inputSourceManager.availableSources.isEmpty {
                        Text("未检测到可用的键盘输入源。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(inputSourceManager.availableSources) { source in
                                Toggle(isOn: Binding(
                                    get: { appState.enabledInputSourceIDs.contains(source.id) },
                                    set: { isOn in
                                        var updated = appState.enabledInputSourceIDs
                                        if isOn {
                                            updated.insert(source.id)
                                        } else {
                                            updated.remove(source.id)
                                        }
                                        appState.enabledInputSourceIDs = updated
                                    }
                                )) {
                                    HStack(spacing: 6) {
                                        Text(source.name)
                                            .font(.system(size: 12.5))
                                        if source.id == inputSourceManager.currentSourceID {
                                            Text("当前")
                                                .font(.system(size: 10, weight: .medium))
                                                .foregroundStyle(.secondary)
                                                .padding(.horizontal, 5)
                                                .padding(.vertical, 1)
                                                .background(Color.secondary.opacity(0.14), in: Capsule())
                                        }
                                    }
                                }
                                .disabled(!appState.followInputSource)
                            }
                        }
                    }
                }
            }
        }
    }

    private var systemSection: some View {
        SettingsGroupBox(title: "系统") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("开机自动启动", isOn: Binding(
                    get: { appState.launchAtLogin },
                    set: { appState.setLaunchAtLogin($0) }
                ))

                if let err = appState.launchAtLoginError {
                    Text(err)
                        .font(.caption)
                        .foregroundStyle(.red)
                }

                Divider()

                HStack {
                    Text("版本")
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("键谱 v\(Self.appVersion)")
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private static var appVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.3"
    }
}

struct SettingsGroupBox<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(alignment: .leading) {
                content
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.75)
            )
        }
    }
}
