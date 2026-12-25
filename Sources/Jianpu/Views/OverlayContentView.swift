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

        override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
            isDragEnabled
        }

        override func hitTest(_ point: NSPoint) -> NSView? {
            isDragEnabled ? super.hitTest(point) : nil
        }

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

/// Ensures text remains crisp and readable at very low background opacity (down to 10%)
/// even when a dark theme floats over a pure white background (or a light theme over dark).
private struct LegibleTextModifier: ViewModifier {
    let theme: ThemePalette
    let bgOpacity: Double
    let systemIsDark: Bool

    private var isDarkAppearance: Bool {
        theme.isGlass ? systemIsDark : (theme.tone == .dark)
    }

    func body(content: Content) -> some View {
        if isDarkAppearance {
            let strength = min(1.0, max(0.0, (0.85 - bgOpacity) / 0.55))
            content
                .shadow(color: Color.black.opacity(0.95 * strength), radius: 0.9, x: 0, y: 0)
                .shadow(color: Color.black.opacity(0.90 * strength), radius: 1.8, x: 0, y: 0.5)
                .shadow(color: Color.black.opacity(0.78 * strength), radius: 3.0, x: 0, y: 1.0)
        } else {
            let strength = min(1.0, max(0.0, (0.70 - bgOpacity) / 0.45))
            content
                .shadow(color: Color.white.opacity(0.90 * strength), radius: 1.0, x: 0, y: 0)
                .shadow(color: Color.white.opacity(0.75 * strength), radius: 2.0, x: 0, y: 0.5)
        }
    }
}

private extension View {
    func legibleText(theme: ThemePalette, bgOpacity: Double, systemIsDark: Bool) -> some View {
        modifier(LegibleTextModifier(theme: theme, bgOpacity: bgOpacity, systemIsDark: systemIsDark))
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
                    switch appState.displayMode {
                    case .index:
                        ShuangpinIndexView(
                            scheme: sp,
                            sortMode: appState.sortMode,
                            theme: theme,
                            bgOpacity: appState.opacity,
                            systemIsDark: appState.systemIsDark,
                            isInteractive: appState.isOverlayInteractive,
                            engine: appState.engine
                        )
                    case .keyboard:
                        ShuangpinKeyboardView(
                            scheme: sp,
                            theme: theme,
                            bgOpacity: appState.opacity,
                            systemIsDark: appState.systemIsDark,
                            isInteractive: appState.isOverlayInteractive,
                            engine: appState.engine
                        )
                    }
                case .wubi(let wubi):
                    WubiChartView(
                        scheme: wubi,
                        theme: theme,
                        bgOpacity: appState.opacity,
                        systemIsDark: appState.systemIsDark,
                        isInteractive: appState.isOverlayInteractive
                    )
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .overlay {
            if appState.isOverlayInteractive {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(theme.accentColor, lineWidth: 2)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct ShuangpinIndexView: View {
    let scheme: ShuangpinScheme
    let sortMode: SortMode
    let theme: ThemePalette
    let bgOpacity: Double
    let systemIsDark: Bool
    let isInteractive: Bool
    let engine: ShuangpinEngine

    private var lowOpacityDarkBadgeOpacity: Double {
        let isDark = theme.isGlass ? systemIsDark : (theme.tone == .dark)
        guard isDark else { return 0 }
        return 0.48 * min(1.0, max(0.0, (0.80 - bgOpacity) / 0.55))
    }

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
                                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                .foregroundStyle(theme.accentColor)
                            Text("→")
                                .font(.system(size: 11))
                                .foregroundStyle(theme.secondaryTextColor)
                            Text(item.displayKey)
                                .font(.system(size: 13, weight: .bold, design: .monospaced))
                                .foregroundStyle(theme.accentColor)
                                .padding(.horizontal, lowOpacityDarkBadgeOpacity > 0 ? 4 : 0)
                                .background(
                                    Color.black.opacity(lowOpacityDarkBadgeOpacity),
                                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                )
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
            .legibleText(theme: theme, bgOpacity: bgOpacity, systemIsDark: systemIsDark)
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
                                    bgOpacity: bgOpacity,
                                    systemIsDark: systemIsDark,
                                    badgeBackingOpacity: lowOpacityDarkBadgeOpacity,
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
    let bgOpacity: Double
    let systemIsDark: Bool
    let badgeBackingOpacity: Double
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
                        .foregroundStyle(theme.secondaryTextColor.opacity(0.75))

                    Text(row.displayKey)
                        .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.accentColor)
                        .frame(minWidth: 18, alignment: .center)
                        .background(
                            Color.black.opacity(badgeBackingOpacity),
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                }
                .frame(height: 18)
            }
        }
        .legibleText(theme: theme, bgOpacity: bgOpacity, systemIsDark: systemIsDark)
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

private struct ShuangpinKeyboardView: View {
    let scheme: ShuangpinScheme
    let theme: ThemePalette
    let bgOpacity: Double
    let systemIsDark: Bool
    let isInteractive: Bool
    let engine: ShuangpinEngine

    private var lowOpacityDarkBadgeOpacity: Double {
        let isDark = theme.isGlass ? systemIsDark : (theme.tone == .dark)
        guard isDark else { return 0 }
        return 0.48 * min(1.0, max(0.0, (0.80 - bgOpacity) / 0.55))
    }

    var body: some View {
        let specials = engine.specialInitials(for: scheme)
        let specialByKey = engine.specialInitialByKey(for: scheme)
        let keyFinals = engine.keyFinals(for: scheme)

        VStack(spacing: 8) {
            // Top bar (entire strip is drag area when interactive)
            HStack(spacing: 10) {
                Text("\(scheme.shortName) · 键盘图")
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
                                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(theme.accentColor)
                            Text("→")
                                .font(.system(size: 10.5))
                                .foregroundStyle(theme.secondaryTextColor)
                            Text(item.displayKey)
                                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(theme.accentColor)
                                .padding(.horizontal, lowOpacityDarkBadgeOpacity > 0 ? 4 : 0)
                                .background(
                                    Color.black.opacity(lowOpacityDarkBadgeOpacity),
                                    in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                )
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
            .legibleText(theme: theme, bgOpacity: bgOpacity, systemIsDark: systemIsDark)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(isInteractive ? theme.accentColor.opacity(0.12) : cardFill)
            .overlay(TopBarDragArea(isEnabled: isInteractive))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(isInteractive ? theme.accentColor.opacity(0.65) : theme.borderColor, lineWidth: isInteractive ? 1 : 0.75)
            )

            // Three staggered QWERTY rows
            VStack(spacing: 6) {
                // Row 1: Q - P (10 keys)
                HStack(spacing: 6) {
                    ForEach(ShuangpinEngine.keyRows[0], id: \.self) { keyChar in
                        ShuangpinKeycapView(
                            keyChar: keyChar,
                            finals: keyFinals[keyChar] ?? [],
                            specialInitial: specialByKey[keyChar],
                            theme: theme,
                            bgOpacity: bgOpacity,
                            systemIsDark: systemIsDark,
                            badgeBackingOpacity: lowOpacityDarkBadgeOpacity,
                            cardFill: cardFill
                        )
                    }
                }

                // Row 2: A - ; (10 keys, slight stagger)
                HStack(spacing: 6) {
                    ForEach(ShuangpinEngine.keyRows[1], id: \.self) { keyChar in
                        ShuangpinKeycapView(
                            keyChar: keyChar,
                            finals: keyFinals[keyChar] ?? [],
                            specialInitial: specialByKey[keyChar],
                            theme: theme,
                            bgOpacity: bgOpacity,
                            systemIsDark: systemIsDark,
                            badgeBackingOpacity: lowOpacityDarkBadgeOpacity,
                            cardFill: cardFill
                        )
                    }
                }
                .padding(.leading, 16)

                // Row 3: Z - M (7 keys, keyboard stagger)
                HStack(spacing: 6) {
                    ForEach(ShuangpinEngine.keyRows[2], id: \.self) { keyChar in
                        ShuangpinKeycapView(
                            keyChar: keyChar,
                            finals: keyFinals[keyChar] ?? [],
                            specialInitial: specialByKey[keyChar],
                            theme: theme,
                            bgOpacity: bgOpacity,
                            systemIsDark: systemIsDark,
                            badgeBackingOpacity: lowOpacityDarkBadgeOpacity,
                            cardFill: cardFill
                        )
                    }
                }
                .padding(.leading, 44)
                .padding(.trailing, 150)
            }
        }
    }

    private var cardFill: Color {
        if theme.isGlass {
            return Color.primary.opacity(0.05 * bgOpacity)
        }
        return theme.panelColor.opacity(bgOpacity * 0.76)
    }
}

private struct ShuangpinKeycapView: View {
    let keyChar: String
    let finals: [FinalItem]
    let specialInitial: String?
    let theme: ThemePalette
    let bgOpacity: Double
    let systemIsDark: Bool
    let badgeBackingOpacity: Double
    let cardFill: Color

    private var displayLetter: String {
        keyChar == ";" ? ";" : keyChar.uppercased()
    }

    private var isSpecial: Bool {
        specialInitial != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(displayLetter)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(isSpecial ? theme.accentColor : theme.titleColor)

                Spacer(minLength: 0)

                if let specialInitial {
                    Text(specialInitial)
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(theme.accentColor)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            badgeBackingOpacity > 0
                                ? Color.black.opacity(badgeBackingOpacity)
                                : theme.accentColor.opacity(0.16),
                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                        )
                }
            }

            Spacer(minLength: 0)

            if finals.isEmpty {
                Text("—")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(theme.secondaryTextColor.opacity(0.55))
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(finals) { item in
                        Text(item.label)
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(theme.textColor)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                }
            }
        }
        .legibleText(theme: theme, bgOpacity: bgOpacity, systemIsDark: systemIsDark)
        .padding(.horizontal, 7)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, minHeight: 68, maxHeight: 68, alignment: .topLeading)
        .background(cardFill)
        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(
                    isSpecial ? theme.accentColor.opacity(0.85) : theme.borderColor,
                    lineWidth: isSpecial ? 1.4 : 0.75
                )
        )
    }
}

private struct WubiChartView: View {
    let scheme: WubiScheme
    let theme: ThemePalette
    let bgOpacity: Double
    let systemIsDark: Bool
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
            .legibleText(theme: theme, bgOpacity: bgOpacity, systemIsDark: systemIsDark)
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
                                    bgOpacity: bgOpacity,
                                    systemIsDark: systemIsDark,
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
    let bgOpacity: Double
    let systemIsDark: Bool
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
        .legibleText(theme: theme, bgOpacity: bgOpacity, systemIsDark: systemIsDark)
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
