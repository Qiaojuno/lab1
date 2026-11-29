import Foundation
import SwiftUI

/// Fireside: one timed question a day that everyone in the chat answers on their own time.
enum FiresideGame {
    static let info = GameInfo(
        id: .fireside,
        title: "Fireside",
        tagline: "One question. Everyone answers.",
        symbol: "quote.bubble.fill",
        tint: HF.Palette.fireside,
        turnSeconds: 30
    )
}

// MARK: - Entry (travels inside the iMessage URL)

/// One person's answer. Encoded compactly: `{"t":"..."}` for an answer, `{"k":true}` for a skip.
/// Decoding is lenient because entries arrive from other phones: missing or malformed fields
/// become an empty, skipped entry instead of a failure, and text is clamped.
struct FiresideEntry: Codable, Equatable, Sendable {
    var text: String
    var skipped: Bool

    static let skip = FiresideEntry(text: "", skipped: true)

    init(text: String, skipped: Bool = false) {
        let clean = skipped ? "" : FiresideText.sanitize(text)
        self.text = clean
        self.skipped = skipped || clean.isEmpty
    }

    private enum CodingKeys: String, CodingKey {
        case text = "t"
        case skipped = "k"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let rawText = (try? container.decodeIfPresent(String.self, forKey: .text)) ?? ""
        let rawSkipped = (try? container.decodeIfPresent(Bool.self, forKey: .skipped)) ?? false
        let clean = rawSkipped ? "" : FiresideText.sanitize(rawText)
        text = clean
        skipped = rawSkipped || clean.isEmpty
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if skipped {
            try container.encode(true, forKey: .skipped)
        } else {
            try container.encode(text, forKey: .text)
        }
    }
}

// MARK: - Text limits and cleanup

/// Caps and cleanup for answer text and names. Everything shown from another phone goes
/// through here first. Never logs content.
enum FiresideText {
    static let maxCharacters = 280
    /// Byte ceiling so a 280-character answer made of long emoji sequences can't blow up the
    /// message URL. 280 x 4 covers any single-scalar text, including CJK and plain emoji.
    static let maxUTF8 = 1_120
    static let maxNameCharacters = 40

    /// While typing: hard caps only. No trimming, so a trailing space the user just typed survives.
    static func limit(_ raw: String) -> String {
        var out = ""
        var characters = 0
        var bytes = 0
        for character in raw {
            let size = String(character).utf8.count
            if characters >= maxCharacters || bytes + size > maxUTF8 { break }
            out.append(character)
            characters += 1
            bytes += size
        }
        return out
    }

    /// For sending, and for showing text that came from another phone: drops control and
    /// direction-override characters, turns tabs into spaces, keeps at most one blank line in a
    /// row, applies the caps, and trims the ends.
    static func sanitize(_ raw: String) -> String {
        var out = ""
        var characters = 0
        var bytes = 0
        var newlineRun = 0
        for character in raw {
            var piece = character
            if character.isNewline {
                newlineRun += 1
                if newlineRun > 2 { continue }
                piece = "\n"
            } else if character == "\t" {
                newlineRun = 0
                piece = " "
            } else if isStripped(character) {
                continue
            } else {
                newlineRun = 0
            }
            let size = String(piece).utf8.count
            if characters >= maxCharacters || bytes + size > maxUTF8 { break }
            out.append(piece)
            characters += 1
            bytes += size
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A display name from another phone: one line, short, never empty.
    static func displayName(_ raw: String) -> String {
        var out = ""
        var characters = 0
        for character in raw {
            if characters >= maxNameCharacters { break }
            if character.isNewline || isStripped(character) { continue }
            out.append(character == "\t" ? " " : character)
            characters += 1
        }
        let trimmed = out.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "Someone" : trimmed
    }

    /// C0/C1 control characters (tab and newlines are handled by the callers) and the bidi
    /// override/isolate marks that can visually reorder text.
    private static func isStripped(_ character: Character) -> Bool {
        if character == "\t" { return false }
        for scalar in character.unicodeScalars {
            let value = scalar.value
            if value < 0x20 || (value >= 0x7F && value < 0xA0) { return true }
            if value >= 0x202A && value <= 0x202E { return true }
            if value >= 0x2066 && value <= 0x2069 { return true }
        }
        return false
    }
}

// MARK: - "New" tracking (this phone only)

/// Which other people's answers this phone has already shown, per round. Stores only round and
/// user IDs (no content) in UserDefaults, capped to the most recent rounds.
enum FiresideSeenStore {
    private static let key = "hf.fireside.seen.v1"
    private static let maxRounds = 40
    private static let maxIDsPerRound = 64
    private static let maxIDLength = 128

    static func seenIDs(roundID: String) -> Set<String> {
        let records = UserDefaults.standard.array(forKey: key) as? [[String]] ?? []
        guard let record = records.first(where: { $0.first == roundID }) else { return [] }
        return Set(record.dropFirst())
    }

    static func markSeen(_ ids: Set<String>, roundID: String) {
        guard !roundID.isEmpty, roundID.count <= maxIDLength else { return }
        var records = UserDefaults.standard.array(forKey: key) as? [[String]] ?? []
        var merged: Set<String> = []
        if let index = records.firstIndex(where: { $0.first == roundID }) {
            merged = Set(records[index].dropFirst())
            records.remove(at: index)
        }
        for id in ids where id.count <= maxIDLength {
            merged.insert(id)
        }
        let kept = Array(merged.sorted().prefix(maxIDsPerRound))
        records.append([roundID] + kept)
        if records.count > maxRounds {
            records.removeFirst(records.count - maxRounds)
        }
        UserDefaults.standard.set(records, forKey: key)
    }

    /// Previews only: forget a round so "New" pills show again.
    static func forget(roundID: String) {
        var records = UserDefaults.standard.array(forKey: key) as? [[String]] ?? []
        records.removeAll { $0.first == roundID }
        UserDefaults.standard.set(records, forKey: key)
    }
}
