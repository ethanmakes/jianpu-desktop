import AppKit
import SwiftUI

@MainActor
final class OnboardingWindowController: NSObject, NSWindowDelegate {
    private let appState: AppState
    private let onRecordingStateChanged: (Bool) -> Void
    private var window: NSWindow?

    init(appState: AppState, onRecordingStateChanged: @escaping (Bool) -> Void) {
        self.appState = appState
        self.onRecordingStateChanged = onRecordingStateChanged
        super.init()
    }

    func show() {
        if window == nil {
            let view = OnboardingView(
                appState: appState,
                onRecordingStateChanged: onRecordingStateChanged,
                onComplete: { [weak self] in
                    self?.appState.hasCompletedOnboarding = true
                    self?.window?.close()
                }
            )
            let hosting = NSHostingController(rootView: view)
            let win = NSWindow(contentViewController: hosting)
            win.title = "欢迎使用键谱"
            win.styleMask = [.titled, .closable]
            win.setContentSize(NSSize(width: 440, height: 320))
            win.center()
            win.isReleasedWhenClosed = false
            win.delegate = self
            self.window = win
        }

        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        onRecordingStateChanged(false)
    }
}

private struct OnboardingView: View {
    @ObservedObject var appState: AppState
    let onRecordingStateChanged: (Bool) -> Void
    let onComplete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("欢迎使用《键谱》")
                    .font(.system(size: 20, weight: .bold))
                Text("练双拼时按快捷键唤出悬浮韵母索引，瞄一眼再按隐藏，不抢焦点、不打断打字。为避免与现有键位冲突，请先录制你的呼出快捷键。")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("显隐悬浮窗（必填）")
                            .font(.system(size: 13, weight: .semibold))
                        Text("按一次淡入显示，再按一次淡出隐藏")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HotKeyRecorderView(
                        shortcut: $appState.mainHotKey,
                        placeholder: "点击录制主快捷键",
                        conflictingShortcuts: [appState.searchHotKey, appState.adjustPositionHotKey].compactMap { $0 },
                        allowClear: false,
                        onRecordingStateChanged: onRecordingStateChanged
                    )
                }

                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("搜索拼音（选填）")
                            .font(.system(size: 13, weight: .semibold))
                        Text("不录也能用，随时可在菜单栏或设置中补充")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HotKeyRecorderView(
                        shortcut: $appState.searchHotKey,
                        placeholder: "选填，点击录制",
                        conflictingShortcuts: [appState.mainHotKey, appState.adjustPositionHotKey].compactMap { $0 },
                        allowClear: true,
                        onRecordingStateChanged: onRecordingStateChanged
                    )
                }
            }

            Spacer()

            HStack {
                Text("之后可随时点击菜单栏图标打开设置修改")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("完成并开始使用") {
                    onComplete()
                }
                .buttonStyle(.borderedProminent)
                .disabled(appState.mainHotKey == nil)
            }
        }
        .padding(22)
        .frame(width: 440, height: 320)
    }
}
