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

    func testMultiDisplayCGToAppKitConversionAndClamping() {
        // Primary display 1440x900 at (0,0); Secondary 1920x1080 to the right with aligned tops
        let primary = ScreenBounds(
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875)
        )
        let secondary = ScreenBounds(
            frame: CGRect(x: 1440, y: -180, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 1440, y: -180, width: 1920, height: 1055)
        )
        let screens = [primary, secondary]
        let panelSize = CGSize(width: 600, height: 420)

        // Caret on secondary screen near bottom-left in CG coords (x=1500, y=900, h=20)
        let cgCaret = CGRect(x: 1500, y: 900, width: 2, height: 20)
        let appKitCaret = FollowAnchorLayout.cgRectToAppKit(cgCaret, primaryScreenHeight: 900)
        // Expected AppKit Y = 900 - 900 - 20 = -20
        XCTAssertEqual(appKitCaret.origin.y, -20, accuracy: 0.01)

        let target = FollowAnchorLayout.targetScreen(for: appKitCaret, screens: screens)
        XCTAssertEqual(target, secondary)

        let origin = FollowAnchorLayout.computeOverlayOrigin(
            anchorAppKitRect: appKitCaret,
            panelSize: panelSize,
            targetVisibleFrame: secondary.visibleFrame,
            verticalOffset: 60
        )
        // Must stay strictly inside secondary screen (never crossing x < 1440 into primary!)
        XCTAssertGreaterThanOrEqual(origin.x, secondary.visibleFrame.minX)
        XCTAssertLessThanOrEqual(origin.x + panelSize.width, secondary.visibleFrame.maxX)
        XCTAssertGreaterThanOrEqual(origin.y, secondary.visibleFrame.minY)
        XCTAssertLessThanOrEqual(origin.y + panelSize.height, secondary.visibleFrame.maxY)
        // Above caret by 60pt: appKitCaret.maxY (0) + 60 = 60
        XCTAssertEqual(origin.y, 60, accuracy: 0.01)

        // Caret near very top of primary screen -> should flip BELOW caret instead of overflowing top
        let topCaretAppKit = CGRect(x: 700, y: 820, width: 2, height: 20)
        let flippedOrigin = FollowAnchorLayout.computeOverlayOrigin(
            anchorAppKitRect: topCaretAppKit,
            panelSize: panelSize,
            targetVisibleFrame: primary.visibleFrame,
            verticalOffset: 60
        )
        // Below caret: 820 - 60 - 420 = 340
        XCTAssertEqual(flippedOrigin.y, 340, accuracy: 0.01)

        // Small screen (1280x800) with centered caret (640, 390): neither above nor below fits 420pt + clearance,
        // so it must shift horizontally beside the caret/candidate zone rather than covering it!
        let smallVisible = CGRect(x: 0, y: 0, width: 1280, height: 800)
        let midCaret = CGRect(x: 640, y: 390, width: 2, height: 20)
        let smallOrigin = FollowAnchorLayout.computeOverlayOrigin(
            anchorAppKitRect: midCaret,
            panelSize: panelSize,
            targetVisibleFrame: smallVisible,
            verticalOffset: 60
        )
        let overlayRect = CGRect(origin: smallOrigin, size: panelSize)
        let candidateZone = CGRect(x: midCaret.minX, y: midCaret.minY - 36, width: 180, height: 56)
        XCTAssertFalse(overlayRect.intersects(candidateZone), "Overlay should shift horizontally to avoid covering candidate bar on small screens")
    }
}
