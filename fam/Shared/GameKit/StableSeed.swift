import CryptoKit
import Foundation

/// Deterministic seeds. Never use `hashValue` for anything shared between phones:
/// Swift randomises it per launch.
enum StableSeed {
    static func make(_ parts: String...) -> UInt64 {
        let digest = SHA256.hash(data: Data(parts.joined(separator: "|").utf8))
        return digest.prefix(8).reduce(UInt64(0)) { ($0 << 8) | UInt64($1) }
    }
}

/// SplitMix64 — tiny, fast, good enough for picking words and shuffling.
/// Same seed → same sequence on every phone.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// SHA-256 hex of a salted string — used to hide secrets (e.g. Sketchy's word) inside the bubble.
enum SecretHash {
    static func make(_ value: String, salt: String) -> String {
        let digest = SHA256.hash(data: Data((salt + "|" + value).utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
