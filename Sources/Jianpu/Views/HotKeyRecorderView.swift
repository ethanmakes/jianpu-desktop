import AppKit
import JianpuCore
import SwiftUI

private struct RecorderAnchorNSView: NSViewRepresentable {
    let onMount: (NSView) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        DispatchQueue.main.async {
            onMount(view)
        }
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        DispatchQueue.main.async {
            onMount(nsView)
        }
    }
}

struct HotKeyRecorderView: View {
    let slot: HotKeySlot
    @Binding var activeSlot: HotKeySlot?
    @Binding var shortcut: HotKeyShortcut?
    var placeholder: String = "点击录制快捷键"
    var conflictingShortcuts: [HotKeyShortcut] = []
    var allowClear: Bool = true

    @State private var errorHint: String?
    @State private var keyMonitor: Any?
    @State private var mouseMonitor: Any?
    @State private var anchorView: NSView?

    private var isRecording: Bool {
        activeSlot == slot
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Button {
                    if isRecording {
                        activeSlot = nil
                    } else {
                        errorHint = nil
                        activeSlot = slot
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
                    .background(
                        RecorderAnchorNSView { view in
                            anchorView = view
                        }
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
        .onChange(of: isRecording) { _, nowRecording in
            if nowRecording {
                installMonitors()
            } else {
                removeMonitors()
            }
        }
        .onAppear {
            if isRecording {
                installMonitors()
            }
        }
        .onDisappear {
            removeMonitors()
            if activeSlot == slot {
                activeSlot = nil
            }
        }
    }

    private func installMonitors() {
        removeMonitors()

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard activeSlot == slot else { return event }

            // Esc cancels recording
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                errorHint = nil
                activeSlot = nil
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
            if conflictingShortcuts.contains(candidate) {
                errorHint = "与已有快捷键重复，请换一个组合"
                return nil
            }

            shortcut = candidate
            errorHint = nil
            activeSlot = nil
            return nil
        }

        // Clicking outside this recorder cancels recording while letting the click pass through
        // (so clicking another recorder seamlessly switches activeSlot to the new one).
        mouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
            guard activeSlot == slot else { return event }
            if let view = anchorView,
               event.window === view.window {
                let localPoint = view.convert(event.locationInWindow, from: nil)
                if view.bounds.contains(localPoint) {
                    return event
                }
            }
            errorHint = nil
            activeSlot = nil
            return event
        }
    }

    private func removeMonitors() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        if let mouseMonitor {
            NSEvent.removeMonitor(mouseMonitor)
            self.mouseMonitor = nil
        }
    }

    private static let functionKeyCodes: Set<UInt16> = [
        96, 97, 98, 99, 100, 101, 103, 105, 107, 109, 111, 113, 118, 120, 122
    ]
}
