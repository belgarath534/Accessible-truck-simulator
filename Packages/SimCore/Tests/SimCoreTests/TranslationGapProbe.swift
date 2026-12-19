import XCTest
@testable import SimCore

/// Run with TR_PROBE=<json file of English strings>: prints those the Turkish table doesn't translate.
final class TranslationGapProbe: XCTestCase {
    func testProbe() throws {
        guard let path = ProcessInfo.processInfo.environment["TR_PROBE"] else { return }
        let list = try JSONDecoder().decode([String].self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        let t = Translator()
        t.load(language: "tr", table: Translator.bundledTable("tr"))
        var gaps: [String] = []
        for s in list {
            // Fill blanks with sample words, like the game would.
            var filled = s
            var n = 0
            while let r = filled.range(of: "{\(n)}") { filled.replaceSubrange(r, with: n % 2 == 0 ? "12" : "Ridgeport"); n += 1 }
            let out = t.translate(filled)
            let english = out.range(of: #"\b(the|you|your|and|to|is|of|with|for|a)\b"#, options: [.regularExpression, .caseInsensitive]) != nil
            if out == filled || english { gaps.append(s) }
        }
        let data = try JSONEncoder().encode(gaps)
        try data.write(to: URL(fileURLWithPath: path + ".gaps.json"))
        print("GAPS \(gaps.count) of \(list.count)")
    }
}
