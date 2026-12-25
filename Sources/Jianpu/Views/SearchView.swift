import AppKit
import JianpuCore
import SwiftUI

struct SearchView: View {
    @ObservedObject var appState: AppState
    @ObservedObject var viewModel: SearchViewModel
    let onDismiss: () -> Void

    var body: some View {
        let theme = appState.resolvedTheme
        let scheme = appState.currentScheme

        ZStack {
            if !theme.isGlass {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.bgColor)
            }

            VStack(alignment: .leading, spacing: 12) {
                if scheme.isWubi {
                    wubiNoticeView(theme: theme)
                } else {
                    shuangpinSearchView(theme: theme, scheme: scheme)
                }
            }
            .padding(16)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(theme.borderColor, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func wubiNoticeView(theme: ThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 16))
                    .foregroundStyle(theme.accentColor)
                Text("五笔 86 模式暂不支持搜索")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(theme.titleColor)
                Spacer()
                Text("Esc 关闭")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.secondaryTextColor)
            }

            Text("当前搜索仅支持七套双拼方案（输入完整拼音查两键编码）。如需搜索，请在设置中切换到双拼方案。")
                .font(.system(size: 12.5))
                .foregroundStyle(theme.textColor)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)
        }
    }

    private func shuangpinSearchView(theme: ThemePalette, scheme: AnyScheme) -> some View {
        let result = appState.engine.search(scheme: scheme, rawQuery: viewModel.query)

        return VStack(alignment: .leading, spacing: 12) {
            // Search bar
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(theme.secondaryTextColor)

                SearchTextField(
                    text: $viewModel.query,
                    focusTrigger: viewModel.focusTrigger,
                    placeholder: "输入完整拼音（如 shuang、an）或两键码…",
                    textColor: NSColor(theme.textColor),
                    onCommitOrCancel: onDismiss
                )
                .frame(height: 24)

                Text(scheme.shortName)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(theme.accentColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(theme.accentColor.opacity(0.14), in: Capsule())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                theme.isGlass ? Color.primary.opacity(0.06) : theme.panelColor.opacity(0.8),
                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(theme.borderColor, lineWidth: 0.75)
            )

            // Result area
            resultArea(result: result, theme: theme)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func resultArea(result: SearchResult, theme: ThemePalette) -> some View {
        switch result {
        case .empty:
            HStack {
                Text("输入完整拼音出两键答案，按 Esc 或回车关闭并返回原窗口")
                    .font(.system(size: 12.5))
                    .foregroundStyle(theme.secondaryTextColor)
                Spacer()
            }

        case .wubiUnsupported:
            Text("五笔 86 模式暂不支持搜索，仅支持双拼方案。")
                .font(.system(size: 13))
                .foregroundStyle(theme.secondaryTextColor)

        case .ok(let isCodeLookup, _, let displayPinyin, let example, _, let keys, _):
            HStack(spacing: 14) {
                HStack(spacing: 6) {
                    ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                        Text(key == ";" ? ";" : key.uppercased())
                            .font(.system(size: 24, weight: .bold, design: .monospaced))
                            .foregroundStyle(theme.accentColor)
                            .frame(width: 42, height: 42)
                            .background(
                                theme.isGlass ? Color.primary.opacity(0.08) : theme.panelColor,
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .strokeBorder(theme.accentColor.opacity(0.45), lineWidth: 1.2)
                            )
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(displayPinyin)
                            .font(.system(size: 17, weight: .semibold, design: .monospaced))
                            .foregroundStyle(theme.titleColor)
                        if let example {
                            Text(example)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(theme.secondaryTextColor)
                        }
                    }
                    Text(isCodeLookup ? "两键码反查 · Esc / 回车关闭" : "Esc / 回车关闭并返回")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.secondaryTextColor)
                }

                Spacer(minLength: 0)
            }

        case .incomplete(_, let hint):
            Text(hint)
                .font(.system(size: 13))
                .foregroundStyle(theme.secondaryTextColor)

        case .notFound(_, let hint, let cross):
            VStack(alignment: .leading, spacing: 4) {
                Text(hint)
                    .font(.system(size: 13))
                    .foregroundStyle(theme.textColor)
                if let cross, let currentCode = cross.codeInCurrent {
                    Text("提示：\(cross.schemeName)中 \(cross.codeInOther.uppercased()) 对应 \(cross.displayPinyin)，当前方案为 \(currentCode.uppercased())")
                        .font(.system(size: 11.5))
                        .foregroundStyle(theme.accentColor)
                }
            }
        }
    }
}

private struct SearchTextField: NSViewRepresentable {
    @Binding var text: String
    let focusTrigger: Int
    let placeholder: String
    let textColor: NSColor
    let onCommitOrCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onCommitOrCancel: onCommitOrCancel)
    }

    func makeNSView(context: Context) -> NSTextField {
        let tf = NSTextField()
        tf.isBordered = false
        tf.drawsBackground = false
        tf.focusRingType = .none
        tf.font = NSFont.monospacedSystemFont(ofSize: 15, weight: .medium)
        tf.placeholderString = placeholder
        tf.textColor = textColor
        tf.delegate = context.coordinator
        return tf
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        nsView.textColor = textColor
        if context.coordinator.lastFocusTrigger != focusTrigger {
            context.coordinator.lastFocusTrigger = focusTrigger
            DispatchQueue.main.async {
                nsView.window?.makeFirstResponder(nsView)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        @Binding var text: String
        let onCommitOrCancel: () -> Void
        var lastFocusTrigger: Int = -1

        init(text: Binding<String>, onCommitOrCancel: @escaping () -> Void) {
            self._text = text
            self.onCommitOrCancel = onCommitOrCancel
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let tf = obj.object as? NSTextField else { return }
            text = tf.stringValue
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if commandSelector == #selector(NSResponder.insertNewline(_:))
                || commandSelector == #selector(NSResponder.cancelOperation(_:)) {
                onCommitOrCancel()
                return true
            }
            return false
        }
    }
}
