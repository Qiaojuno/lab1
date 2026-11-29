import Foundation
import Messages

/// Ties a Messages conversation on this phone to a fam thread, and remembers each
/// round's MSSession so every update replaces the same bubble instead of stacking new ones.
@MainActor
enum ThreadResolver {
    /// Messages gives each participant a per-device UUID, so this is stable on this phone only.
    static func fingerprint(_ conversation: MSConversation) -> String {
        let ids = ([conversation.localParticipantIdentifier] + conversation.remoteParticipantIdentifiers)
            .map(\.uuidString)
            .sorted()
        return SecretHash.make(ids.joined(separator: ","), salt: "thread")
    }

    static func link(fingerprint: String, to threadID: String) {
        FamStore.shared.update { d in
            for key in d.threads.keys where d.threads[key]?.fingerprint == fingerprint && key != threadID {
                d.threads[key]?.fingerprint = nil
            }
            d.threads[threadID]?.fingerprint = fingerprint
        }
    }

    static func remember(_ session: MSSession?, roundID: String, threadID: String) {
        guard let session,
              let data = try? NSKeyedArchiver.archivedData(withRootObject: session, requiringSecureCoding: true)
        else { return }
        FamStore.shared.update { d in
            d.threads[threadID]?.sessions[roundID] = data
        }
    }

    static func session(roundID: String, threadID: String) -> MSSession? {
        guard let data = FamStore.shared.thread(threadID)?.sessions[roundID] else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: MSSession.self, from: data)
    }
}
