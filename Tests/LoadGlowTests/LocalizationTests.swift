import XCTest
@testable import LoadGlow

final class LocalizationTests: XCTestCase {
    func testOnlyTheFirstLanguageCounts() {
        XCTAssertEqual(appLanguage(for: ["ko-KR", "en-US"]), "ko")
        XCTAssertEqual(appLanguage(for: ["ja-JP", "ko-KR"]), "ja")
        // Korean or Japanese second, Konkani (kok), and nothing at all.
        for others in [["fr-FR", "ko-KR"], ["en-US", "ja-JP"], ["kok-IN"], []] { XCTAssertEqual(appLanguage(for: others), "en") }
    }

    /// A text missing from a file would quietly show up in English.
    func testEveryFileHasEveryTextInTheCode() throws {
        let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../..")
        func keys(_ language: String) throws -> Set<String> {
            let file = project.appendingPathComponent("Localization/\(language).lproj/Localizable.strings")
            let texts = try XCTUnwrap(NSDictionary(contentsOf: file) as? [String: String])
            for (key, text) in texts {
                XCTAssertEqual(key.components(separatedBy: "%").count, text.components(separatedBy: "%").count, key)
            }
            return Set(texts.keys.map { $0.replacingOccurrences(of: "%lld", with: "%@") })
        }
        let sources = project.appendingPathComponent("Sources/LoadGlow")
        let code = try FileManager.default.contentsOfDirectory(at: sources, includingPropertiesForKeys: nil)
            .map { try String(contentsOf: $0, encoding: .utf8) }.joined()
        let used: [String] = code.matches(of: #/localized\("((?:[^"\\]|\\\((?:[^()]|\([^()]*\))*\))*)"\)/#).map {
            String($0.1).replacing(#/\\\((?:[^()]|\([^()]*\))*\)/#, with: "%@")
        }
        XCTAssertEqual(used.count, code.components(separatedBy: "localized(\"").count - 1, "a text this test cannot read")
        for language in ["en", "ko", "ja"] { XCTAssertEqual(try keys(language), Set(used), language) }
    }
}
