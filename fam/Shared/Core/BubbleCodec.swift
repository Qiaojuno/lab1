import Compression
import Foundation

/// Everything one bubble carries.
struct BubblePayload: Codable {
    var v: Int = 1
    var round: RoundState
    var family: FamilyState
    var participants: Int
}

/// Packs a payload into the bubble's URL and back.
/// JSON → zlib → URL-safe base64, size-capped both ways. Incoming bubbles come from other
/// phones, so decoding is defensive: bounded decompression, version check, clamping (OWASP MASTG:
/// treat IPC/serialized input as untrusted).
enum BubbleCodec {
    static let currentVersion = 1
    static let maxEncodedBytes = 24_000       // test on real devices; shrink games' data if this trips
    static let maxDecodedBytes = 256_000
    static let maxPlayers = 12

    enum DecodeError: Error { case missing, tooLarge, corrupt, newerVersion }

    static func url(for payload: BubblePayload) -> URL? {
        guard let json = try? JSONEncoder().encode(payload),
              let packed = deflate(json) else { return nil }
        let encoded = base64URL(packed)
        guard encoded.utf8.count <= maxEncodedBytes else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "fam.app"          // placeholder domain; also the web fallback later
        components.path = "/play"
        components.queryItems = [URLQueryItem(name: "p", value: encoded)]
        return components.url
    }

    static func decode(_ url: URL) -> Result<BubblePayload, DecodeError> {
        guard let value = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "p" })?.value else { return .failure(.missing) }
        guard value.utf8.count <= maxEncodedBytes else { return .failure(.tooLarge) }
        guard let packed = fromBase64URL(value),
              let json = inflate(packed, limit: maxDecodedBytes),
              var payload = try? JSONDecoder().decode(BubblePayload.self, from: json) else {
            return .failure(.corrupt)
        }
        guard payload.v <= currentVersion else { return .failure(.newerVersion) }
        guard DayKey.isValid(payload.round.day),
              payload.round.entries.count <= maxPlayers,
              payload.round.roundID.count <= 200,
              payload.round.threadID.count <= 100 else { return .failure(.corrupt) }
        payload.participants = min(max(payload.participants, 1), maxPlayers)
        payload.family.sanitize()
        payload.round.entries = payload.round.entries.mapValues { (entry: PlayerEntry) -> PlayerEntry in
            var e = entry
            e.name = String(e.name.prefix(30))
            e.score = min(max(e.score, 0), 1_000_000)
            e.elapsed = min(max(e.elapsed, 0), 3_600)
            return e
        }
        return .success(payload)
    }

    // MARK: - Compression (raw DEFLATE via Apple's Compression framework)

    private static func deflate(_ data: Data) -> Data? {
        let capacity = data.count + 1_024
        var out = Data(count: capacity)
        let written = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            data.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
                guard let d = dst.bindMemory(to: UInt8.self).baseAddress,
                      let s = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_encode_buffer(d, capacity, s, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0 else { return nil }
        return out.prefix(written)
    }

    /// Output is capped at `limit`, so a malicious bubble can't expand into a huge buffer.
    private static func inflate(_ data: Data, limit: Int) -> Data? {
        var out = Data(count: limit)
        let written = out.withUnsafeMutableBytes { (dst: UnsafeMutableRawBufferPointer) -> Int in
            data.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
                guard let d = dst.bindMemory(to: UInt8.self).baseAddress,
                      let s = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                return compression_decode_buffer(d, limit, s, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0, written < limit else { return nil }
        return out.prefix(written)
    }

    // MARK: - URL-safe base64

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func fromBase64URL(_ string: String) -> Data? {
        var s = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        s += String(repeating: "=", count: (4 - s.count % 4) % 4)
        return Data(base64Encoded: s)
    }
}
