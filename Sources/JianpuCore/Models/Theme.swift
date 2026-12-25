import SwiftUI

public enum ThemeSelection: String, Codable, CaseIterable, Sendable, Identifiable {
    case system
    case porcelain
    case cinnabar
    case gazette
    case midnight
    case basalt
    case pineink
    case glass
    case charcoalOrange

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .system: return "跟随系统"
        case .porcelain: return "青瓷（浅）"
        case .cinnabar: return "笺纸（浅）"
        case .gazette: return "刊物（浅）"
        case .midnight: return "深靛（深）"
        case .basalt: return "玄石（深）"
        case .pineink: return "松烟（深）"
        case .glass: return "玻璃"
        case .charcoalOrange: return "炭橙（高对比）"
        }
    }
}

public enum ThemeTone: String, Sendable {
    case light
    case dark
}

public struct ThemePalette: Sendable, Equatable {
    public let id: String
    public let name: String
    public let tone: ThemeTone
    public let isGlass: Bool
    public let bgHex: UInt32
    public let panelHex: UInt32
    public let textHex: UInt32
    public let titleHex: UInt32
    public let accentHex: UInt32
    public let accentHoverHex: UInt32

    public var bgColor: Color { Color(hex: bgHex) }
    public var panelColor: Color { Color(hex: panelHex) }
    public var textColor: Color { isGlass ? Color(nsColor: .labelColor) : Color(hex: textHex) }
    public var titleColor: Color { isGlass ? Color(nsColor: .labelColor) : Color(hex: titleHex) }
    public var accentColor: Color { isGlass ? Color(nsColor: .systemBlue) : Color(hex: accentHex) }
    public var accentHoverColor: Color { isGlass ? Color(nsColor: .systemBlue) : Color(hex: accentHoverHex) }

    public var secondaryTextColor: Color {
        if isGlass {
            return Color(nsColor: .secondaryLabelColor)
        }
        return tone == .dark
            ? Color(hex: textHex).opacity(0.84)
            : Color(hex: textHex).opacity(0.72)
    }

    public var borderColor: Color {
        if isGlass {
            return Color(nsColor: .separatorColor).opacity(0.6)
        }
        return tone == .dark
            ? Color.white.opacity(0.14)
            : Color(hex: textHex).opacity(0.16)
    }

    /// Exact color values copied from website src/lib/themes.js
    public static let porcelain = ThemePalette(
        id: "porcelain",
        name: "青瓷",
        tone: .light,
        isGlass: false,
        bgHex: 0xFCFEFF,
        panelHex: 0xE1EEF2,
        textHex: 0x20354A,
        titleHex: 0x102D4C,
        accentHex: 0x1954BC,
        accentHoverHex: 0x123F97
    )

    public static let cinnabar = ThemePalette(
        id: "cinnabar",
        name: "笺纸",
        tone: .light,
        isGlass: false,
        bgHex: 0xFFF4DB,
        panelHex: 0xEDDBBA,
        textHex: 0x443126,
        titleHex: 0x722D21,
        accentHex: 0x9F3021,
        accentHoverHex: 0x792015
    )

    public static let gazette = ThemePalette(
        id: "gazette",
        name: "刊物",
        tone: .light,
        isGlass: false,
        bgHex: 0xF5F6EC,
        panelHex: 0xD8E2D6,
        textHex: 0x242F29,
        titleHex: 0x103F30,
        accentHex: 0x005B40,
        accentHoverHex: 0x004431
    )

    public static let midnight = ThemePalette(
        id: "midnight",
        name: "深靛",
        tone: .dark,
        isGlass: false,
        bgHex: 0x182740,
        panelHex: 0x0D172C,
        textHex: 0xD6E3F8,
        titleHex: 0xE7F5FF,
        accentHex: 0x7DCFFF,
        accentHoverHex: 0xACE4FF
    )

    public static let basalt = ThemePalette(
        id: "basalt",
        name: "玄石",
        tone: .dark,
        isGlass: false,
        bgHex: 0x1C1E1B,
        panelHex: 0x10110F,
        textHex: 0xE0E3D9,
        titleHex: 0xF4F6ED,
        accentHex: 0xB7D77D,
        accentHoverHex: 0xD2EAA5
    )

    public static let pineink = ThemePalette(
        id: "pineink",
        name: "松烟",
        tone: .dark,
        isGlass: false,
        bgHex: 0x201C18,
        panelHex: 0x161311,
        textHex: 0xE5DCD0,
        titleHex: 0xF5EEE4,
        accentHex: 0xD4A36A,
        accentHoverHex: 0xE5BC89
    )

    public static let glass = ThemePalette(
        id: "glass",
        name: "玻璃",
        tone: .light,
        isGlass: true,
        bgHex: 0x000000,
        panelHex: 0x000000,
        textHex: 0x000000,
        titleHex: 0x000000,
        accentHex: 0x007AFF,
        accentHoverHex: 0x007AFF
    )

    public static let charcoalOrange = ThemePalette(
        id: "charcoalOrange",
        name: "炭橙",
        tone: .dark,
        isGlass: false,
        bgHex: 0x1C1C1E,
        panelHex: 0x2C2C2E,
        textHex: 0xFFFFFF,
        titleHex: 0xFFFFFF,
        accentHex: 0xFF9F0A,
        accentHoverHex: 0xFFB340
    )

    public static func resolve(_ selection: ThemeSelection, systemIsDark: Bool) -> ThemePalette {
        switch selection {
        case .system:
            return systemIsDark ? .midnight : .porcelain
        case .porcelain: return .porcelain
        case .cinnabar: return .cinnabar
        case .gazette: return .gazette
        case .midnight: return .midnight
        case .basalt: return .basalt
        case .pineink: return .pineink
        case .glass: return .glass
        case .charcoalOrange: return .charcoalOrange
        }
    }
}

public extension Color {
    init(hex: UInt32) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
