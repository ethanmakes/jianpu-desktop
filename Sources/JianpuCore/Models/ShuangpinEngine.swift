import Foundation

public enum PositionMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case fixed
    case follow

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .fixed: return "固定"
        case .follow: return "跟随"
        }
    }
}

public enum FollowStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case beginner
    case proficient

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .beginner: return "新手模式"
        case .proficient: return "熟练模式"
        }
    }
}

public enum DisplayMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case index
    case keyboard

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .index: return "速查索引"
        case .keyboard: return "键盘图"
        }
    }
}

public enum SortMode: String, Codable, CaseIterable, Sendable, Identifiable {
    case dictionary
    case frequency

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .dictionary: return "字典序"
        case .frequency: return "频率序"
        }
    }
}

public struct FinalItem: Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let group: String
    public let rank: Int
    public let note: String?

    public init(id: String, label: String, group: String, rank: Int, note: String? = nil) {
        self.id = id
        self.label = label
        self.group = group
        self.rank = rank
        self.note = note
    }
}

public struct FinalGroupInfo: Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let title: String
}

public struct IndexRow: Sendable, Equatable, Identifiable {
    public let finalItem: FinalItem
    public let key: String

    public var id: String { finalItem.id }
    public var displayKey: String { key == ";" ? ";" : key.uppercased() }
}

public struct IndexGroup: Sendable, Equatable, Identifiable {
    public let info: FinalGroupInfo
    public let rows: [IndexRow]

    public var id: String { info.id }
}

public struct SpecialInitialRow: Sendable, Equatable, Identifiable {
    public let initial: String
    public let key: String

    public var id: String { initial }
    public var displayKey: String { key.uppercased() }
}

public struct CrossSchemeHint: Sendable, Equatable {
    public let schemeID: String
    public let schemeName: String
    public let syllable: String
    public let displayPinyin: String
    public let example: String?
    public let matchedAsCode: Bool
    public let codeInOther: String
    public let codeInCurrent: String?
}

public enum SearchResult: Sendable, Equatable {
    case empty
    case wubiUnsupported
    case ok(
        isCodeLookup: Bool,
        syllable: String,
        displayPinyin: String,
        example: String?,
        code: String,
        keys: [String],
        alternatives: [String]
    )
    case incomplete(query: String, hint: String)
    case notFound(query: String, hint: String, cross: CrossSchemeHint?)
}

public final class ShuangpinEngine: Sendable {
    public static let shared = ShuangpinEngine()

    public static let specialInitialOrder = ["zh", "ch", "sh"]
    private static let normalInitials: Set<Character> = Set("bpmfdtnlgkhjqxrzcsyw")

    /// Three-row QWERTY keyboard layout matching website shuangpin.js
    public static let keyRows: [[String]] = [
        ["q", "w", "e", "r", "t", "y", "u", "i", "o", "p"],
        ["a", "s", "d", "f", "g", "h", "j", "k", "l", ";"],
        ["z", "x", "c", "v", "b", "n", "m"],
    ]

    /// Ordering of multiple finals on the same keycap (compound finals first, single vowels last)
    private static let keyboardFinalOrder: [String] = [
        "uo", "ue", "üe", "ui", "ing", "uai", "iang", "uang", "ong", "iong", "ia", "ua",
        "ai", "ei", "ao", "ou", "an", "en", "ang", "eng", "er",
        "ian", "iao", "iu", "ie", "in", "un", "uan",
        "a", "o", "e", "i", "u", "ü",
    ]
    private static let keyboardFinalRank: [String: Int] = Dictionary(
        uniqueKeysWithValues: keyboardFinalOrder.enumerated().map { ($0.element, $0.offset) }
    )

    public static let finalGroups: [FinalGroupInfo] = [
        FinalGroupInfo(id: "a", label: "a", title: "a 组"),
        FinalGroupInfo(id: "e", label: "e", title: "e 组"),
        FinalGroupInfo(id: "i", label: "i", title: "i 组"),
        FinalGroupInfo(id: "o", label: "o", title: "o 组"),
        FinalGroupInfo(id: "u", label: "u · ü", title: "u · ü 组"),
    ]

    /// Three-column layout matching website: [a, e] | [i, o] | [u·ü]
    public static let columnLayout: [[String]] = [
        ["a", "e"],
        ["i", "o"],
        ["u"],
    ]

    /// 34 finals with exact frequency ranks matching website shuangpin.js
    public static let finals: [FinalItem] = [
        FinalItem(id: "uang", label: "uang", group: "u", rank: 1),
        FinalItem(id: "iang", label: "iang", group: "i", rank: 2),
        FinalItem(id: "ian", label: "ian", group: "i", rank: 3),
        FinalItem(id: "iao", label: "iao", group: "i", rank: 4),
        FinalItem(id: "ing", label: "ing", group: "i", rank: 5),
        FinalItem(id: "ang", label: "ang", group: "a", rank: 6),
        FinalItem(id: "eng", label: "eng", group: "e", rank: 7),
        FinalItem(id: "ong", label: "ong", group: "o", rank: 8),
        FinalItem(id: "an", label: "an", group: "a", rank: 9),
        FinalItem(id: "en", label: "en", group: "e", rank: 10),
        FinalItem(id: "ai", label: "ai", group: "a", rank: 11),
        FinalItem(id: "ei", label: "ei", group: "e", rank: 12),
        FinalItem(id: "ao", label: "ao", group: "a", rank: 13),
        FinalItem(id: "ou", label: "ou", group: "o", rank: 14),
        FinalItem(id: "ie", label: "ie", group: "i", rank: 15),
        FinalItem(id: "in", label: "in", group: "i", rank: 16),
        FinalItem(id: "iu", label: "iu", group: "i", rank: 17),
        FinalItem(id: "ui", label: "ui", group: "u", rank: 18),
        FinalItem(id: "un", label: "un", group: "u", rank: 19),
        FinalItem(id: "uo", label: "uo", group: "u", rank: 20),
        FinalItem(id: "ia", label: "ia", group: "i", rank: 21),
        FinalItem(id: "ua", label: "ua", group: "u", rank: 22),
        FinalItem(id: "uai", label: "uai", group: "u", rank: 23),
        FinalItem(id: "uan", label: "uan", group: "u", rank: 24),
        FinalItem(id: "ue", label: "ue", group: "u", rank: 25, note: "j/q/x/y 后"),
        FinalItem(id: "ü", label: "ü", group: "u", rank: 26, note: "n/l 后"),
        FinalItem(id: "üe", label: "üe", group: "u", rank: 27, note: "n/l 后"),
        FinalItem(id: "iong", label: "iong", group: "i", rank: 28),
        FinalItem(id: "a", label: "a", group: "a", rank: 29),
        FinalItem(id: "o", label: "o", group: "o", rank: 30),
        FinalItem(id: "e", label: "e", group: "e", rank: 31),
        FinalItem(id: "i", label: "i", group: "i", rank: 32),
        FinalItem(id: "u", label: "u", group: "u", rank: 33),
        FinalItem(id: "er", label: "er", group: "e", rank: 34),
    ]

    private let repository: SchemeRepository
    private let syllableAliases: [String: String]
    private let syllablePrefixes: Set<String>
    private let charToSyllable: [String: String]
    private let reverseMaps: [String: [String: [String]]]

    public init(repository: SchemeRepository = .shared) {
        self.repository = repository

        let base = Set(repository.syllables)
        var aliases: [String: String] = [:]
        for s in repository.syllables {
            aliases[s] = s
        }
        let stems = ["j", "q", "x", "y"]
        let tails = [("v", "u"), ("ve", "ue"), ("van", "uan"), ("vn", "un")]
        for stem in stems {
            for (from, to) in tails {
                let canonical = stem + to
                if base.contains(canonical) {
                    aliases[stem + from] = canonical
                }
            }
        }
        self.syllableAliases = aliases

        var prefixes: Set<String> = []
        for key in aliases.keys {
            if key.count > 1 {
                for len in 1..<key.count {
                    prefixes.insert(String(key.prefix(len)))
                }
            }
        }
        self.syllablePrefixes = prefixes

        var c2s: [String: String] = [:]
        for (syllable, char) in repository.examples {
            c2s[char] = syllable
        }
        self.charToSyllable = c2s

        var rev: [String: [String: [String]]] = [:]
        for scheme in repository.shuangpinSchemes {
            var map: [String: [String]] = [:]
            for canonical in repository.syllables {
                if let encoded = Self.encodeSyllable(scheme: scheme, syllable: canonical) {
                    map[encoded, default: []].append(canonical)
                }
            }
            rev[scheme.id] = map
        }
        self.reverseMaps = rev
    }

    public func specialInitials(for scheme: ShuangpinScheme) -> [SpecialInitialRow] {
        Self.specialInitialOrder.compactMap { initial in
            guard let key = scheme.specialInitials[initial] else { return nil }
            return SpecialInitialRow(initial: initial, key: key)
        }
    }

    public func specialInitialByKey(for scheme: ShuangpinScheme) -> [String: String] {
        var map: [String: String] = [:]
        for item in specialInitials(for: scheme) {
            map[item.key] = item.initial
        }
        return map
    }

    public func keyFinals(for scheme: ShuangpinScheme) -> [String: [FinalItem]] {
        var map: [String: [FinalItem]] = [:]
        for row in Self.keyRows {
            for key in row {
                map[key] = []
            }
        }
        for finalItem in Self.finals {
            if let key = scheme.finals[finalItem.id], map[key] != nil {
                map[key, default: []].append(finalItem)
            }
        }
        for key in map.keys {
            map[key]?.sort {
                (Self.keyboardFinalRank[$0.id] ?? 99) < (Self.keyboardFinalRank[$1.id] ?? 99)
            }
        }
        return map
    }

    public func indexGroups(for scheme: ShuangpinScheme, sortMode: SortMode) -> [IndexGroup] {
        Self.finalGroups.map { group in
            var rows: [IndexRow] = Self.finals
                .filter { $0.group == group.id }
                .compactMap { item in
                    guard let key = scheme.finals[item.id] else { return nil }
                    return IndexRow(finalItem: item, key: key)
                }

            switch sortMode {
            case .frequency:
                rows.sort { $0.finalItem.rank < $1.finalItem.rank }
            case .dictionary:
                rows.sort {
                    Self.dictionaryKey($0.finalItem.label)
                        .localizedCompare(Self.dictionaryKey($1.finalItem.label)) == .orderedAscending
                }
            }
            return IndexGroup(info: group, rows: rows)
        }
    }

    private static func dictionaryKey(_ label: String) -> String {
        label.replacingOccurrences(of: "ü", with: "v")
    }

    public static func prettyPinyin(_ syllable: String) -> String {
        syllable.replacingOccurrences(of: "v", with: "ü")
    }

    private static func normalizeFinalSpelling(_ finalPart: String) -> String {
        if finalPart == "v" { return "ü" }
        if finalPart == "ve" { return "üe" }
        return finalPart
    }

    public static func encodeSyllable(scheme: ShuangpinScheme, syllable: String) -> String? {
        let s = syllable.lowercased()
        guard !s.isEmpty else { return nil }

        if let zero = scheme.zeroInitials[s] {
            return zero
        }

        for initial in specialInitialOrder {
            if s.hasPrefix(initial) {
                let tail = normalizeFinalSpelling(String(s.dropFirst(initial.count)))
                if !tail.isEmpty, let fKey = scheme.finals[tail], let iKey = scheme.specialInitials[initial] {
                    return iKey + fKey
                }
                return nil
            }
        }

        guard let first = s.first, normalInitials.contains(first) else { return nil }
        let tail = normalizeFinalSpelling(String(s.dropFirst()))
        guard !tail.isEmpty, let fKey = scheme.finals[tail] else { return nil }
        return String(first) + fKey
    }

    public static func normalizeSearchInput(_ raw: String) -> String {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "ü", with: "v")
            .replacingOccurrences(of: "u:", with: "v")
        let decomposed = trimmed.decomposedStringWithCanonicalMapping
        let stripped = decomposed.unicodeScalars.filter { scalar in
            !(0x0300...0x036F).contains(scalar.value)
        }
        let str = String(String.UnicodeScalarView(stripped))
        let removeSet = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "'’·"))
        return str.components(separatedBy: removeSet).joined()
    }

    public func decodeCode(scheme: ShuangpinScheme, code: String) -> [String] {
        reverseMaps[scheme.id]?[code] ?? []
    }

    private func crossSchemeHint(currentScheme: ShuangpinScheme, normalized: String) -> CrossSchemeHint? {
        guard !normalized.isEmpty else { return nil }
        for other in repository.shuangpinSchemes where other.id != currentScheme.id {
            var syllable: String?
            var matchedAsCode = false

            if let canonical = syllableAliases[normalized] {
                syllable = canonical
            } else if normalized.count == 2 {
                let decoded = decodeCode(scheme: other, code: normalized)
                if let first = decoded.first {
                    syllable = first
                    matchedAsCode = true
                }
            }

            guard let found = syllable,
                  let codeInOther = matchedAsCode ? normalized : Self.encodeSyllable(scheme: other, syllable: found) else {
                continue
            }

            return CrossSchemeHint(
                schemeID: other.id,
                schemeName: other.name,
                syllable: found,
                displayPinyin: Self.prettyPinyin(found),
                example: repository.examples[found],
                matchedAsCode: matchedAsCode,
                codeInOther: codeInOther,
                codeInCurrent: Self.encodeSyllable(scheme: currentScheme, syllable: found)
            )
        }
        return nil
    }

    public func search(scheme: AnyScheme, rawQuery: String) -> SearchResult {
        switch scheme {
        case .wubi:
            return .wubiUnsupported
        case .shuangpin(let sp):
            return search(shuangpin: sp, rawQuery: rawQuery)
        }
    }

    public func search(shuangpin scheme: ShuangpinScheme, rawQuery: String) -> SearchResult {
        let raw = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return .empty }

        var effective = raw
        var viaChar: String? = nil
        if raw.count == 1, let mapped = charToSyllable[raw] {
            effective = mapped
            viaChar = raw
        }

        let query = Self.normalizeSearchInput(effective)
        guard !query.isEmpty else { return .empty }

        // 1) Full pinyin takes priority
        if let canonical = syllableAliases[query],
           let code = Self.encodeSyllable(scheme: scheme, syllable: canonical) {
            let keys = code.map { String($0) }
            return .ok(
                isCodeLookup: false,
                syllable: canonical,
                displayPinyin: Self.prettyPinyin(canonical),
                example: repository.examples[canonical] ?? viaChar,
                code: code,
                keys: keys,
                alternatives: []
            )
        }

        // 2) Two-key reverse lookup
        if query.count == 2 {
            if syllablePrefixes.contains(query) {
                return .incomplete(query: query, hint: "再输入一个字母，补全拼音。")
            }
            let decoded = decodeCode(scheme: scheme, code: query)
            if let primary = decoded.first {
                let keys = query.map { String($0) }
                return .ok(
                    isCodeLookup: true,
                    syllable: primary,
                    displayPinyin: decoded.map(Self.prettyPinyin).joined(separator: " / "),
                    example: repository.examples[primary],
                    code: query,
                    keys: keys,
                    alternatives: Array(decoded.dropFirst())
                )
            }
            return .notFound(
                query: query,
                hint: "这个两键码在当前方案里没有对应音节。",
                cross: crossSchemeHint(currentScheme: scheme, normalized: query)
            )
        }

        if syllablePrefixes.contains(query) {
            return .incomplete(query: query, hint: "继续输入完整拼音，例如 shuang、chuang、an。")
        }

        return .notFound(
            query: query,
            hint: "没有找到这个拼音或两键码。",
            cross: crossSchemeHint(currentScheme: scheme, normalized: query)
        )
    }
}
