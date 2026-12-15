import Foundation

/// Plays the game in another language (1.5.1: Turkish). Everything the game says or shows is written in English;
/// this turns it into the player's language just before it's spoken or shown.
///
/// The table maps English to the translation. A key can have numbered blanks, like
/// `"Speed {0} {1}."` → `"Hız {0} {1}."`: whatever fills a blank is translated too (so units and cargo names
/// come out right), and the order of the blanks can change. Text that isn't in the table is split into sentences
/// and each sentence is tried on its own. Anything still unknown stays in English, so a missing line never
/// breaks the game.
public final class Translator {
    public static let shared = Translator()

    /// "en" (no translation) or a language code like "tr".
    public private(set) var language = "en"
    /// The BCP 47 voice language for speech, e.g. "tr-TR". Nil for English.
    public var voiceLanguage: String? {
        switch language {
        case "tr": return "tr-TR"
        default: return nil
        }
    }
    public var isTranslating: Bool { language != "en" && !exact.isEmpty }

    private var exact: [String: String] = [:]
    private struct Template {
        let regex: NSRegularExpression
        /// Which blank each capture group fills, in order.
        let blanks: [Int]
        let output: String
    }
    private var templates: [Template] = []
    /// Templates by their first word, so each sentence only tries the few that could match.
    private var templatesByFirstWord: [String: [Int]] = [:]
    private var templatesStartingWithBlank: [Int] = []
    private var cache: [String: String] = [:]
    private let lock = NSLock()

    public init() {}

    /// Sets the language and its table (English → translation). An empty table or "en" turns translation off.
    public func load(language: String, table: [String: String]) {
        lock.lock(); defer { lock.unlock() }
        self.language = language
        exact = [:]
        templates = []
        templatesByFirstWord = [:]
        templatesStartingWithBlank = []
        cache = [:]
        guard language != "en" else { return }
        let blank = try! NSRegularExpression(pattern: #"\{(\d+)\}"#)
        // Longer keys first: the more specific line wins.
        for (rawKey, value) in table.sorted(by: { $0.key.count > $1.key.count }) {
            let key = Translator.normalize(rawKey)
            let out = value.trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty, !out.isEmpty else { continue }
            let ns = key as NSString
            let matches = blank.matches(in: key, range: NSRange(location: 0, length: ns.length))
            if matches.isEmpty {
                exact[key] = out
                continue
            }
            var pattern = "^"
            var blanks: [Int] = []
            var last = 0
            for m in matches {
                pattern += NSRegularExpression.escapedPattern(for: ns.substring(with: NSRange(location: last, length: m.range.location - last)))
                let before = m.range.location > 0 ? ns.substring(with: NSRange(location: m.range.location - 1, length: 1)) : ""
                if before.first?.isLetter == true {
                    // A blank stuck to a word is a plural ending: "minute{1}" is minute, minutes.
                    pattern += "([a-z]{0,2})"
                } else {
                    // A blank never runs across the end of a sentence ("1.5" is fine, ". " is not).
                    pattern += #"((?:(?![.!?] ).)+?)"#
                }
                blanks.append(Int(ns.substring(with: m.range(at: 1))) ?? 0)
                last = m.range.location + m.range.length
            }
            pattern += NSRegularExpression.escapedPattern(for: ns.substring(from: last)) + "$"
            // Too little fixed text ("{0} to {1}") would match almost anything: those stay out.
            let literal = blank.stringByReplacingMatches(in: key, range: NSRange(location: 0, length: ns.length), withTemplate: "")
            guard literal.filter(\.isLetter).count >= 3, !Translator.connectorOnly(literal) else { continue }
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { continue }
            let index = templates.count
            templates.append(Template(regex: regex, blanks: blanks, output: out))
            if let first = matches.first, first.range.location == 0 {
                templatesStartingWithBlank.append(index)
            } else {
                templatesByFirstWord[Translator.firstWord(key), default: []].append(index)
            }
        }
    }

    /// The languages the game can be played in, besides English.
    public static let languages = ["tr"]

    /// The translation table that ships with the game for a language, or an empty one.
    public static func bundledTable(_ language: String) -> [String: String] {
        guard languages.contains(language),
              let url = Bundle.module.url(forResource: language, withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let table = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return table
    }

    /// Loads the bundled table for a language ("en" turns translation off).
    public func use(_ language: String) {
        load(language: language, table: Translator.bundledTable(language))
    }

    /// The text in the player's language.
    public func translate(_ text: String) -> String {
        guard language != "en", !exact.isEmpty || !templates.isEmpty else { return text }
        lock.lock(); defer { lock.unlock() }
        if let hit = cache[text] { return hit }
        let result = localizeNumbers(translateLocked(text, depth: 0))
        if cache.count > 4_000 { cache.removeAll() }
        cache[text] = result
        return result
    }

    private func translateLocked(_ text: String, depth: Int) -> String {
        let leading = String(text.prefix { $0.isWhitespace })
        let trailing = String(text.reversed().prefix { $0.isWhitespace }.reversed())
        let core = Translator.normalize(text)
        guard !core.isEmpty else { return text }
        if let whole = single(core, depth: depth) { return leading + whole + trailing }
        // Several sentences: each one on its own, and a list ("45 miles per hour, gear 6, fuel 80 percent.")
        // item by item.
        let sentences = Translator.sentences(core)
        // Several sentences in a row can be one line of the table (a truck's description), so try the longest
        // run first.
        var parts: [String] = []
        var i = 0
        while i < sentences.count {
            var matched = false
            if sentences.count > 1 {
                for end in stride(from: sentences.count, to: i + 1, by: -1) {
                    if let hit = exact[sentences[i..<end].joined(separator: " ")] {
                        parts.append(hit); i = end; matched = true; break
                    }
                }
            }
            if matched { continue }
            parts.append(single(sentences[i], depth: depth) ?? list(sentences[i], depth: depth) ?? sentences[i])
            i += 1
        }
        let joined = parts.joined(separator: " ")
        return joined == core ? text : leading + joined + trailing
    }

    /// "furniture" in the middle of a sentence, from the table's "Furniture".
    private func lowercasedHit(_ s: String) -> String? {
        guard let first = s.first, first.isLowercase else { return nil }
        guard let hit = exact[first.uppercased() + s.dropFirst()], let h = hit.first else { return nil }
        return String(h).lowercased(with: Locale(identifier: language)) + hit.dropFirst()
    }

    /// A comma list, translated item by item, or nil if nothing in it is known.
    private func list(_ s: String, depth: Int) -> String? {
        guard s.contains(", ") else { return nil }
        var body = s
        var end = ""
        if let last = body.last, ".!?:".contains(last) { end = String(last); body.removeLast() }
        var any = false
        let items = body.components(separatedBy: ", ").map { item -> String in
            if let t = single(item, depth: depth) ?? single(item + end, depth: depth).map({ String($0.dropLast(end.count)) }) {
                any = true
                return t
            }
            return item
        }
        return any ? items.joined(separator: ", ") + end : nil
    }

    /// One sentence or label, or nil if there's no translation.
    private func single(_ s: String, depth: Int) -> String? {
        if let hit = exact[s] { return hit }
        // "Bank: $1,200" style labels with a value after a colon.
        guard depth < 3 else { return nil }
        let ns = s as NSString
        let range = NSRange(location: 0, length: ns.length)
        // Templates that start with the same word come first: they're more specific than ones starting with a blank.
        let candidates = (templatesByFirstWord[Translator.firstWord(s)] ?? []).sorted() + templatesStartingWithBlank.sorted()
        for i in candidates {
            let t = templates[i]
            guard let m = t.regex.firstMatch(in: s, range: range) else { continue }
            var out = t.output
            for (group, blank) in t.blanks.enumerated() {
                let filled = ns.substring(with: m.range(at: group + 1))
                let translated = exact[filled] ?? lowercasedHit(filled) ?? translateLocked(filled, depth: depth + 1)
                out = out.replacingOccurrences(of: "{\(blank)}", with: translated)
            }
            return out
        }
        return nil
    }

    /// Turkish writes 1.250 for 1,250 and 1,5 for 1.5, and says "1250 dolar" for $1,250. Numbers are left as
    /// plain digits so the voice reads them naturally.
    private func localizeNumbers(_ s: String) -> String {
        guard language == "tr", s.contains(where: \.isNumber) else { return s }
        var out = s
        func sub(_ pattern: String, _ template: String) {
            guard let re = try? NSRegularExpression(pattern: pattern) else { return }
            out = re.stringByReplacingMatches(in: out, range: NSRange(location: 0, length: (out as NSString).length),
                                              withTemplate: template)
        }
        // Thousands commas go first (1,250 → 1250), then decimals (1.5 → 1,5), then money.
        for _ in 0..<3 { sub(#"(\d),(\d{3})(?!\d)"#, "$1$2") }
        sub(#"(\d)\.(\d)"#, "$1,$2")
        sub(#"-\$(\d+)"#, "eksi $1 dolar")
        sub(#"\$(\d+)"#, "$1 dolar")
        sub(#"(\d+) ?%"#, "yüzde $1")
        return out
    }

    /// Fixed text made only of little joining words, like "{0} to {1}" or "{0} from {1}".
    static func connectorOnly(_ literal: String) -> Bool {
        let words = literal.lowercased().split { !$0.isLetter }
        let joiners: Set<Substring> = ["to", "from", "and", "of", "in", "on", "the", "a", "with", "for", "by"]
        return !words.isEmpty && words.allSatisfy { joiners.contains($0) }
    }

    static func normalize(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func firstWord(_ s: String) -> String {
        String(s.prefix { !$0.isWhitespace && $0 != "{" && $0 != ":" && $0 != "," && $0 != "." })
    }

    /// Splits after ". ", "! " and "? " (keeping the mark with its sentence).
    static func sentences(_ s: String) -> [String] {
        var out: [String] = []
        var current = ""
        let chars = Array(s)
        for (i, c) in chars.enumerated() {
            current.append(c)
            if ".!?".contains(c), i + 1 < chars.count, chars[i + 1] == " " {
                // Don't split "3.5" or "St. Louis"-style abbreviations of one capital letter.
                let trimmed = current.trimmingCharacters(in: .whitespaces)
                out.append(trimmed)
                current = ""
            }
        }
        let rest = current.trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { out.append(rest) }
        return out
    }
}

/// The text in the player's language (see `Translator`).
public func tr(_ text: String) -> String { Translator.shared.translate(text) }
