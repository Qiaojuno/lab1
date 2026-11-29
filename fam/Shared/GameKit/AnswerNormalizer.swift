import Foundation

/// Lenient matching for typed answers: case, accents, punctuation, extra spaces,
/// a leading "the", and simple plurals don't matter.
enum AnswerNormalizer {
    static func normalize(_ raw: String) -> String {
        let folded = raw.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                 locale: Locale(identifier: "en_US_POSIX"))
        let kept = folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == " " }
        var out = String(kept).lowercased()
        out = out.split(separator: " ").joined(separator: " ")
        if out.hasPrefix("the ") { out.removeFirst(4) }
        return out
    }

    static func singular(_ word: String) -> String {
        if word.hasSuffix("ies"), word.count > 4 { return String(word.dropLast(3)) + "y" }
        for suffix in ["ches", "shes", "sses", "xes"] where word.hasSuffix(suffix) {
            return String(word.dropLast(2))
        }
        if word.hasSuffix("s"), !word.hasSuffix("ss"), word.count > 3 { return String(word.dropLast()) }
        return word
    }

    static func matches(_ guess: String, _ target: String) -> Bool {
        let g = normalize(guess)
        let t = normalize(target)
        guard !g.isEmpty else { return false }
        return g == t || singular(g) == singular(t)
    }
}
