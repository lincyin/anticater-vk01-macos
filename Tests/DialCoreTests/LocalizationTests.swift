import Foundation
import XCTest

@testable import DialCore

final class LocalizationTests: XCTestCase {
    func testFirstSupportedLanguageWins() {
        let cases: [([String], InterfaceLanguage)] = [
            (["en-US", "zh-Hans-CN"], .english),
            (["ja", "zh-Hant-TW", "en"], .chinese),
            (["fr-CA", "en_GB", "zh-Hans"], .english),
            (["ZH_Hans_CN", "de"], .chinese),
            (["zh", "en"], .chinese),
            (["de", "it"], .english),
            ([], .english),
        ]
        for (list, result) in cases {
            XCTAssertEqual(InterfaceLanguage.preferred(in: list), result, list.description)
        }
    }

    func testCatalogsContainTheSameKeysAndFormatArguments() throws {
        func load(_ language: InterfaceLanguage) throws -> [String: String] {
            let bundle = try XCTUnwrap(language.catalog)
            let file = try XCTUnwrap(bundle.url(forResource: "Localizable", withExtension: "strings"))
            let propertyList = try PropertyListSerialization.propertyList(
                from: Data(contentsOf: file), options: [], format: nil)
            return try XCTUnwrap(propertyList as? [String: String])
        }
        let en = try load(.english)
        let zh = try load(.chinese)
        XCTAssertGreaterThan(en.count, 160)
        XCTAssertEqual(Set(en.keys), Set(zh.keys))
        let format = try NSRegularExpression(pattern: "%(?:ld|@|%)")
        func tokens(_ value: String) -> [String] {
            let text = value as NSString
            return format.matches(in: value, range: NSRange(location: 0, length: text.length)).map {
                text.substring(with: $0.range)
            }
        }
        for (key, value) in en {
            let translated = try XCTUnwrap(zh[key])
            XCTAssertFalse(translated.isEmpty)
            XCTAssertEqual(key, value)
            XCTAssertEqual(tokens(value), tokens(translated), key)
            XCTAssertEqual(InterfaceLanguage.chinese.string(key), translated)
            XCTAssertEqual(InterfaceLanguage.english.string(key), value)
        }
    }

    func testFormattingPreservesUserTextAndDeviceErrors() {
        let name = "50% · %@"
        XCTAssertTrue(tr("Delete “%@”?", name).contains(name))
        XCTAssertTrue(tr("Step %ld, %@", 9, "⌘V").contains("9"))
        XCTAssertTrue(DialError.transport(-1).localizedDescription.contains("FFFFFFFF"))
        XCTAssertTrue(writeTitle(1).contains("1"))
        XCTAssertTrue(writeTitle(5).contains("5"))
        XCTAssertEqual(InterfaceLanguage.chinese.string("Everyday"), "日常控制")
        XCTAssertEqual(InterfaceLanguage.english.string("Everyday"), "Everyday")
        XCTAssertEqual(InterfaceLanguage.chinese.string("Untranslated"), "Untranslated")
    }

    func testLocalizingProfilesNeverChangesTheSavedConfiguration() throws {
        let baseline = try factory()
        for preset in Preset.allCases {
            let chosen = preset.staged(on: baseline)
            XCTAssertEqual(chosen.lamp, baseline.lamp)
            XCTAssertTrue(preset.matches(chosen))
            let original = SavedProfile(name: "My Mix 25% 示例", state: chosen)
            let data = try JSONEncoder().encode(original)
            XCTAssertEqual(try JSONDecoder().decode(SavedProfile.self, from: data), original)
        }
    }
}
