import AppKit
import JianpuCore
import SwiftUI

/// AppKit view that initiates native window dragging ONLY when the user drags on the top bar.
private struct TopBarDragArea: NSViewRepresentable {
    let isEnabled: Bool

    func makeNSView(context: Context) -> TopBarDragNSView {
        let view = TopBarDragNSView()
        view.isDragEnabled = isEnabled
        return view
    }

    func updateNSView(_ nsView: TopBarDragNSView, context: Context) {
        nsView.isDragEnabled = isEnabled
        nsView.window?.invalidateCursorRects(for: nsView)
    }

    final class TopBarDragNSView: NSView {
        var isDragEnabled = false

        override func mouseDown(with event: NSEvent) {
            guard isDragEnabled else {
                super.mouseDown(with: event)
                return
            }
            window?.performDrag(with: event)
        }

        override func resetCursorRects() {
            if isDragEnabled {
                addCursorRect(bounds, cursor: .openHand)
            }
        }
    }
}

struct OverlayContentView: View {
    @ObservedObject var appState: AppState

    var body: some View {
        let theme = appState.resolvedTheme
        let scheme = appState.currentScheme

        ZStack {
            if !theme.isGlass {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(theme.bgColor.opacity(appState.opacity))
            }

            VStack(spacing: 8) {
                switch scheme {
                case .shuangpin(let sp):
                    ShuangpinIndexView(
                        scheme: sp,
                        sortMode: appState.sortMode,
                        theme: theme,
                        bgOpacity: appState.opacity,
                        isInteractive: appState.isOverlayInteractive,
                        engine: appState.engine
                    )
                case .wubi(let wubi):
                    WubiChartView(
                        scheme: wubi,
                        theme: theme,
                        bgOpacity: appState.opacity,
                        isInteractive: appState.isOverlayInteractive
                    )
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    appState.isOverlayInteractive ? theme.accentColor : theme.borderColor,
                    lineWidth: appState.isOverlayInteractive ? 2 : 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ShuangpinIndexView: View {
    let scheme: ShuangpinScheme
    let sortMode: SortMode
    let theme: ThemePalette
    let bgOpacity: Double
    let isInteractive: Bool
    let engine: ShuangpinEngine

    var body: some View {
        let specials = engine.specialInitials(for: scheme)
        let groups = engine.indexGroups(for: scheme, sortMode: sortMode)
        let groupMap = Dictionary(uniqueKeysWithValues: groups.map { ($0.id, $0) })

        VStack(spacing: 8) {
            // Top bar: special initials strip + scheme name (no interactive switcher)
            HStack(spacing: 10) {
                Text(scheme.shortName)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.titleColor)

                Divider()
                    .frame(height: 12)
                    .overlay(theme.borderColor)

                Text("特殊声母")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(theme.secondaryTextColor)

                HStack(spacing: 12) {
                    ForEach(specials) { item in
                        HStack(spacing: 4) {
                            Text(item.initial)
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .foregroundStyle(theme.textColor)
                            Text("→")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondaryTextColor)
                            Text(item.displayKey)
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(theme.accentColor)
                        }
                    }
                }

                Spacer(minLength: 4)

                if isInteractive {
                    Text("拖动此栏移动")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.accentColor.opacity(0.14), in: Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isInteractive ? theme.accentColor.opacity(0.12) : cardFill)
            .overlay(TopBarDragArea(isEnabled: isInteractive))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isInteractive ? theme.accentColor.opacity(0.65) : theme.borderColor, lineWidth: isInteractive ? 1 : 0.75)
            )

            // Three-column dense finals grid: [a, e] | [i, o] | [u·ü]
            HStack(alignment: .top, spacing: 8) {
                ForEach(ShuangpinEngine.columnLayout, id: \.self) { columnIDs in
                    VStack(spacing: 8) {
                        ForEach(columnIDs, id: \.self) { groupID in
                            if let group = groupMap[groupID] {
                                IndexGroupCard(
                                    group: group,
                                    theme: theme,
                                    cardFill: cardFill
                                )
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var cardFill: Color {
        if theme.isGlass {
            return Color.primary.opacity(0.05 * bgOpacity)
        }
        return theme.panelColor.opacity(bgOpacity * 0.72)
    }
}

private struct IndexGroupCard: View {
    let group: IndexGroup
    let theme: ThemePalette
    let cardFill: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(group.info.title)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(theme.titleColor)
                Spacer()
                Text("\(group.rows.count)")
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(theme.secondaryTextColor)
            }
            .padding(.bottom, 1)

            ForEach(group.rows) { row in
                HStack(spacing: 4) {
                    Text(row.finalItem.label)
                        .font(.system(size: 13, weight: .medium, design: .monospaced))
                        .foregroundStyle(theme.textColor)
                        .fixedSize()

                    if let note = row.finalItem.note {
                        Text(note)
                            .font(.system(size: 9.5))
                            .foregroundStyle(theme.secondaryTextColor)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Text("→")
                        .font(.system(size: 10))
                        .foregroundStyle(theme.secondaryTextColor.opacity(0.7))

                    Text(row.displayKey)
                        .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.accentColor)
                        .frame(minWidth: 16, alignment: .trailing)
                }
                .frame(height: 18)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(cardFill)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(theme.borderColor, lineWidth: 0.75)
        )
    }
}

private struct WubiChartView: View {
    let scheme: WubiScheme
    let theme: ThemePalette
    let bgOpacity: Double
    let isInteractive: Bool

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                Text("五笔 86 · 25 键字根图")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.titleColor)

                Spacer()

                Text("Z 学习键（万能键）")
                    .font(.system(size: 11))
                    .foregroundStyle(theme.secondaryTextColor)

                if isInteractive {
                    Text("拖动此栏移动")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(theme.accentColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(theme.accentColor.opacity(0.14), in: Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(isInteractive ? theme.accentColor.opacity(0.12) : cardFill)
            .overlay(TopBarDragArea(isEnabled: isInteractive))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isInteractive ? theme.accentColor.opacity(0.65) : theme.borderColor, lineWidth: isInteractive ? 1 : 0.75)
            )

            // 5 zones × 5 keys grid
            VStack(spacing: 6) {
                ForEach(scheme.zones) { zone in
                    HStack(spacing: 6) {
                        // Zone label pill
                        VStack(spacing: 1) {
                            Text(zone.id)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(theme.accentColor)
                            Text(String(zone.name.prefix(1)))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(theme.titleColor)
                        }
                        .frame(width: 24)

                        ForEach(zone.keys, id: \.self) { keyChar in
                            if let info = scheme.keys[keyChar] {
                                WubiKeyCell(
                                    keyChar: keyChar.uppercased(),
                                    info: info,
                                    theme: theme,
                                    cardFill: cardFill
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    private var cardFill: Color {
        if theme.isGlass {
            return Color.primary.opacity(0.05 * bgOpacity)
        }
        return theme.panelColor.opacity(bgOpacity * 0.72)
    }
}

private struct WubiKeyCell: View {
    let keyChar: String
    let info: WubiKeyInfo
    let theme: ThemePalette
    let cardFill: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(keyChar)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(theme.accentColor)
                Text(info.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(theme.titleColor)
                Spacer(minLength: 0)
                Text(info.code)
                    .font(.system(size: 9.5, design: .monospaced))
                    .foregroundStyle(theme.secondaryTextColor)
            }

            Text(info.roots.joined(separator: " "))
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(theme.textColor)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
        .background(cardFill)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(theme.borderColor, lineWidth: 0.75)
        )
    }
}
