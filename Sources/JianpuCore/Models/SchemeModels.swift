import Foundation

public enum SchemeKind: String, Codable, Sendable {
    case shuangpin
    case wubi
}

public struct SchemeSample: Codable, Sendable, Equatable {
    public let char: String
    public let pinyin: String
    public let code: String
}

public struct SchemeSource: Codable, Sendable, Equatable {
    public let label: String
    public let url: String
}

public struct ShuangpinScheme: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let shortName: String
    public let kind: SchemeKind
    public let tagline: String
    public let description: String
    public let zeroRule: String
    public let specialInitials: [String: String]
    public let finals: [String: String]
    public let zeroInitials: [String: String]
    public let notes: [String]
    public let samples: [SchemeSample]
    public let sources: [SchemeSource]
}

public struct WubiZone: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let hint: String
    public let keys: [String]
}

public struct WubiKeyInfo: Codable, Sendable, Equatable {
    public let zone: String
    public let code: String
    public let name: String
    public let levelOne: String
    public let mnemonic: String
    public let roots: [String]
    public let extra: String
}

public struct WubiScheme: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let shortName: String
    public let kind: SchemeKind
    public let tagline: String
    public let description: String
    public let zones: [WubiZone]
    public let keys: [String: WubiKeyInfo]
    public let notes: [String]
    public let samples: [SchemeSample]
    public let sources: [SchemeSource]
}

public enum AnyScheme: Sendable, Equatable, Identifiable {
    case shuangpin(ShuangpinScheme)
    case wubi(WubiScheme)

    public var id: String {
        switch self {
        case .shuangpin(let s): return s.id
        case .wubi(let w): return w.id
        }
    }

    public var name: String {
        switch self {
        case .shuangpin(let s): return s.name
        case .wubi(let w): return w.name
        }
    }

    public var shortName: String {
        switch self {
        case .shuangpin(let s): return s.shortName
        case .wubi(let w): return w.shortName
        }
    }

    public var kind: SchemeKind {
        switch self {
        case .shuangpin: return .shuangpin
        case .wubi: return .wubi
        }
    }

    public var isWubi: Bool {
        kind == .wubi
    }
}

private struct SyllableFile: Codable {
    let syllables: [String]
}

public final class SchemeRepository: Sendable {
    public static let shared = SchemeRepository()

    public static let defaultSchemeID = "flypy"
    public static let shuangpinOrder = [
        "flypy", "ziranma", "sogou", "microsoft", "abc", "pyjj", "ziguang"
    ]

    public let shuangpinSchemes: [ShuangpinScheme]
    public let wubi86: WubiScheme
    public let allSchemes: [AnyScheme]
    public let syllables: [String]
    public let examples: [String: String]

    public init() {
        let dataURL = Self.resolveDataDirectory()
        let decoder = JSONDecoder()

        var spSchemes: [ShuangpinScheme] = []
        for id in Self.shuangpinOrder {
            let url = dataURL.appendingPathComponent("schemes/\(id).json")
            guard let data = try? Data(contentsOf: url),
                  let scheme = try? decoder.decode(ShuangpinScheme.self, from: data) else {
                fatalError("Failed to load shuangpin scheme: \(id) from \(url.path)")
            }
            spSchemes.append(scheme)
        }
        self.shuangpinSchemes = spSchemes

        let wubiURL = dataURL.appendingPathComponent("schemes/wubi86.json")
        guard let wubiData = try? Data(contentsOf: wubiURL),
              let wubi = try? decoder.decode(WubiScheme.self, from: wubiData) else {
            fatalError("Failed to load wubi86 scheme from \(wubiURL.path)")
        }
        self.wubi86 = wubi

        self.allSchemes = spSchemes.map { .shuangpin($0) } + [.wubi(wubi)]

        let syllablesURL = dataURL.appendingPathComponent("syllables.json")
        if let data = try? Data(contentsOf: syllablesURL),
           let parsed = try? decoder.decode(SyllableFile.self, from: data) {
            self.syllables = parsed.syllables
        } else {
            self.syllables = []
        }

        let examplesURL = dataURL.appendingPathComponent("examples.json")
        if let data = try? Data(contentsOf: examplesURL),
           let parsed = try? decoder.decode([String: String].self, from: data) {
            self.examples = parsed
        } else {
            self.examples = [:]
        }
    }

    public func scheme(id: String) -> AnyScheme {
        allSchemes.first { $0.id == id } ?? .shuangpin(shuangpinSchemes[0])
    }

    private static func resolveDataDirectory() -> URL {
        // 1. Standalone .app bundle: Contents/Resources/Data
        if let resURL = Bundle.main.resourceURL {
            let direct = resURL.appendingPathComponent("Data", isDirectory: true)
            if FileManager.default.fileExists(atPath: direct.path) {
                return direct
            }
        }
        // 2. SwiftPM Bundle.module (swift run / swift test)
        if let moduleURL = Bundle.module.url(forResource: "Data", withExtension: nil) {
            return moduleURL
        }
        fatalError("Could not locate bundled Data directory")
    }
}
