import AppKit
import JianpuCore
import SwiftUI

struct HotKeyRecorderView: View {
    @Binding var shortcut: HotKeyShortcut?
    var placeholder: String = "点击录制快捷键"
    var conflictingShortcut: HotKeyShortcut? = nil
    var allowClear: Bool = true
    var onRecordingStateChanged: ((Bool) -> Void)? = nil

    @State private var isRecording = false
    @State private var errorHint: String?
    @State private var monitor: Any?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    if isRecording {
                        stopRecording()
                    } else {
                        startRecording()
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isRecording {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 7, height: 7)
                            Text("请按下快捷键组合… (Esc 取消)")
                                .font(.system(size: 12))
                                .foregroundStyle(.primary)
                        } else if let shortcut {
                            Text(shortcut.displayString)
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(.primary)
                        } else {
                            Text(placeholder)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                    }
                    .frame(minWidth: 165, minHeight: 26)
                    .padding(.horizontal, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isRecording ? Color.accentColor.opacity(0.12) : Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(
                                isRecording ? Color.accentColor : Color(nsColor: .separatorColor),
                                lineWidth: isRecording ? 1.5 : 1
                            )
                    )
                }
                .buttonStyle(.plain)

                if allowClear, shortcut != nil, !isRecording {
                    Button {
                        shortcut = nil
                        errorHint = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("清除快捷键")
                }
            }

            if let errorHint {
                Text(errorHint)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onDisappear {
            stopRecording()
        }
    }

    private func startRecording() {
        errorHint = nil
        isRecording = true
        onRecordingStateChanged?(true)

        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Esc cancels recording
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                stopRecording()
                return nil
            }

            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            let carbonMods = HotKeyShortcut.carbonModifiers(from: flags)
            let isFunctionKey = Self.functionKeyCodes.contains(event.keyCode)

            if carbonMods == 0 && !isFunctionKey {
                errorHint = "请搭配 ⌘ / ⌥ / ⌃ / ⇧ 修饰键，或使用 F1–F15 功能键"
                return nil
            }

            let candidate = HotKeyShortcut(keyCode: UInt32(event.keyCode), modifiers: carbonMods)
            if let conflict = conflictingShortcut, conflict == candidate {
                errorHint = "与另一快捷键重复，请换一个组合"
                return nil
            }

            shortcut = candidate
            errorHint = nil
            stopRecording()
            return nil
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        if isRecording {
            isRecording = false
            onRecordingStateChanged?(false)
        }
    }

    private static let functionKeyCodes: Set<UInt16> = [
        96, 97, 98, 99, 100, 101, 103, 105, 107, 109, 111, 113, 118, 120, 122
    ]
}
