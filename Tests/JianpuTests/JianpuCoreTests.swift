import XCTest
@testable import JianpuCore

final class JianpuCoreTests: XCTestCase {
    private let repo = SchemeRepository.shared
    private let engine = ShuangpinEngine.shared

    func testAllEightSchemesLoaded() {
        XCTAssertEqual(repo.shuangpinSchemes.count, 7)
        XCTAssertEqual(repo.allSchemes.count, 8)
        XCTAssertEqual(repo.allSchemes.first?.id, "flypy")
        XCTAssertEqual(repo.allSchemes.last?.id, "wubi86")
        XCTAssertEqual(repo.syllables.count, 422)
    }

    func testSampleEncodingsMatchWebsite() {
        let expected: [String: [String: String]] = [
            "flypy":     ["shuang": "ul", "chuang": "il", "zhuang": "vl", "xiang": "xl", "an": "an", "ang": "ah", "a": "aa"],
            "ziranma":   ["shuang": "ud", "chuang": "id", "zhuang": "vd", "xiang": "xd", "an": "an", "ang": "ah", "a": "aa"],
            "sogou":     ["shuang": "ud", "chuang": "id", "zhuang": "vd", "xiang": "xd", "an": "oj", "ang": "oh", "a": "oa"],
            "microsoft": ["shuang": "ud", "chuang": "id", "zhuang": "vd", "xiang": "xd", "an": "oj", "ang": "oh", "a": "oa"],
            "abc":       ["shuang": "vt", "chuang": "et", "zhuang": "at", "xiang": "xt", "an": "oj", "ang": "oh", "a": "oa"],
            "pyjj":      ["shuang": "ih", "chuang": "uh", "zhuang": "vh", "xiang": "xh", "an": "af", "ang": "ag", "a": "aa"],
            "ziguang":   ["shuang": "ig", "chuang": "ag", "zhuang": "ug", "xiang": "xg", "an": "or", "ang": "os", "a": "oa"],
        ]

        for scheme in repo.shuangpinSchemes {
            guard let cases = expected[scheme.id] else {
                XCTFail("Missing expected samples for \(scheme.id)")
                continue
            }
            for (syllable, expectedCode) in cases {
                let actual = ShuangpinEngine.encodeSyllable(scheme: scheme, syllable: syllable)
                XCTAssertEqual(actual, expectedCode, "\(scheme.id) \(syllable)")
            }
        }
    }

    func testAll422SyllablesEncodeAndReverseLookup() {
        for scheme in repo.shuangpinSchemes {
            for syllable in repo.syllables {
                let encoded = ShuangpinEngine.encodeSyllable(scheme: scheme, syllable: syllable)
                XCTAssertNotNil(encoded, "Failed to encode \(syllable) in \(scheme.id)")
                XCTAssertEqual(encoded?.count, 2, "Code should be 2 chars for \(syllable) in \(scheme.id)")
                if let code = encoded {
                    let decoded = engine.decodeCode(scheme: scheme, code: code)
                    XCTAssertTrue(decoded.contains(syllable), "Reverse lookup failed for \(code) -> \(syllable) in \(scheme.id)")
                }
            }
        }
    }

    func testIndexGroupsCountAndSorting() {
        let flypy = repo.shuangpinSchemes.first { $0.id == "flypy" }!
        let dictGroups = engine.indexGroups(for: flypy, sortMode: .dictionary)
        let freqGroups = engine.indexGroups(for: flypy, sortMode: .frequency)

        XCTAssertEqual(dictGroups.count, 5)
        XCTAssertEqual(dictGroups.flatMap(\.rows).count, 34)
        XCTAssertEqual(freqGroups.flatMap(\.rows).count, 34)
        XCTAssertEqual(engine.specialInitials(for: flypy).count, 3)

        // Frequency order in 'u' group starts with uang, ui, un, uo...
        let uFreq = freqGroups.first { $0.id == "u" }!.rows.map(\.id)
        XCTAssertEqual(Array(uFreq.prefix(4)), ["uang", "ui", "un", "uo"])

        // Dictionary order in 'a' group: a, ai, an, ang, ao
        let aDict = dictGroups.first { $0.id == "a" }!.rows.map(\.id)
        XCTAssertEqual(aDict, ["a", "ai", "an", "ang", "ao"])

        // Frequency order in 'a' group: ang, an, ai, ao, a
        let aFreq = freqGroups.first { $0.id == "a" }!.rows.map(\.id)
        XCTAssertEqual(aFreq, ["ang", "an", "ai", "ao", "a"])
    }

    func testSearchBehaviorAndWubiNotice() {
        let flypy = repo.scheme(id: "flypy")
        let wubi = repo.scheme(id: "wubi86")

        if case .ok(let isCode, let syllable, _, _, let code, let keys, _) = engine.search(scheme: flypy, rawQuery: "shuang") {
            XCTAssertFalse(isCode)
            XCTAssertEqual(syllable, "shuang")
            XCTAssertEqual(code, "ul")
            XCTAssertEqual(keys, ["u", "l"])
        } else {
            XCTFail("Expected ok for shuang")
        }

        if case .ok(let isCode, let syllable, _, _, let code, _, _) = engine.search(scheme: flypy, rawQuery: "ah") {
            XCTAssertTrue(isCode)
            XCTAssertEqual(syllable, "ang")
            XCTAssertEqual(code, "ah")
        } else {
            XCTFail("Expected reverse lookup ok for ah")
        }

        if case .incomplete = engine.search(scheme: flypy, rawQuery: "sh") {
            // expected
        } else {
            XCTFail("Expected incomplete for sh")
        }

        XCTAssertEqual(engine.search(scheme: wubi, rawQuery: "shuang"), .wubiUnsupported)
    }

    func testWubi86Has25KeysAndLearningKeyZ() {
        let wubi = repo.wubi86
        XCTAssertEqual(wubi.zones.count, 5)
        let zoneKeys = wubi.zones.flatMap(\.keys)
        XCTAssertEqual(zoneKeys.count, 25)
        for key in zoneKeys {
            XCTAssertNotNil(wubi.keys[key], "Missing wubi key \(key)")
            XCTAssertFalse(wubi.keys[key]!.roots.isEmpty, "Empty roots for \(key)")
        }
        XCTAssertNotNil(wubi.keys["z"])
    }

    func testThemePalettesMatchWebsiteHexValues() {
        XCTAssertEqual(ThemePalette.resolve(.system, systemIsDark: false), .porcelain)
        XCTAssertEqual(ThemePalette.resolve(.system, systemIsDark: true), .midnight)
        XCTAssertTrue(ThemePalette.resolve(.glass, systemIsDark: false).isGlass)

        XCTAssertEqual(ThemePalette.porcelain.bgHex, 0xFCFEFF)
        XCTAssertEqual(ThemePalette.cinnabar.accentHex, 0x9F3021)
        XCTAssertEqual(ThemePalette.gazette.accentHex, 0x005B40)
        XCTAssertEqual(ThemePalette.midnight.bgHex, 0x182740)
        XCTAssertEqual(ThemePalette.basalt.accentHex, 0xB7D77D)
        XCTAssertEqual(ThemePalette.pineink.accentHex, 0xD4A36A)

        let charcoal = ThemePalette.resolve(.charcoalOrange, systemIsDark: false)
        XCTAssertEqual(charcoal.bgHex, 0x1C1C1E)
        XCTAssertEqual(charcoal.panelHex, 0x2C2C2E)
        XCTAssertEqual(charcoal.textHex, 0xFFFFFF)
        XCTAssertEqual(charcoal.accentHex, 0xFF9F0A)
    }

    func testKeyboardLayoutFinalsAndSpecialInitials() {
        let flypy = repo.shuangpinSchemes.first { $0.id == "flypy" }!
        let keyFinals = engine.keyFinals(for: flypy)
        let specialByKey = engine.specialInitialByKey(for: flypy)

        XCTAssertEqual(ShuangpinEngine.keyRows.flatMap { $0 }.count, 27)
        XCTAssertEqual(specialByKey["v"], "zh")
        XCTAssertEqual(specialByKey["i"], "ch")
        XCTAssertEqual(specialByKey["u"], "sh")
        XCTAssertEqual(keyFinals["l"]?.map(\.id), ["iang", "uang"])
    }

    func testHotKeyShortcutDisplayAndCodable() throws {
        let shortcut = HotKeyShortcut(
            keyCode: 49, // Space
            modifiers: HotKeyShortcut.carbonOptionKey | HotKeyShortcut.carbonCmdKey
        )
        XCTAssertEqual(shortcut.displayString, "⌥⌘Space")

        let data = try JSONEncoder().encode(shortcut)
        let decoded = try JSONDecoder().decode(HotKeyShortcut.self, from: data)
        XCTAssertEqual(decoded, shortcut)
    }
}
