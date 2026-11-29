import Messages
import SwiftUI
import UIKit
import UserNotifications

/// Messages plumbing only: reads tapped bubbles, sends updated ones. Rules live in ExtensionModel.
final class MessagesViewController: MSMessagesAppViewController {
    private let model = ExtensionModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        TurnTimer.prune()
        let host = UIHostingController(rootView: ExtensionRootView(model: model))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.backgroundColor = .black
        view.addSubview(host.view)
        host.didMove(toParent: self)

        model.requestExpand = { [weak self] in
            guard let self, self.presentationStyle != .expanded else { return }
            self.requestPresentationStyle(.expanded)
        }
        model.sendBubble = { [weak self] payload, summary in
            self?.send(payload, summary: summary) ?? false
        }
    }

    // MARK: - Lifecycle

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        FamStore.shared.reload()
        model.conversationParticipants = conversation.remoteParticipantIdentifiers.count + 1
        model.fingerprint = ThreadResolver.fingerprint(conversation)
        model.isExpanded = presentationStyle == .expanded
        load(conversation.selectedMessage)
    }

    override func didSelect(_ message: MSMessage, conversation: MSConversation) {
        super.didSelect(message, conversation: conversation)
        load(message)
    }

    /// Someone else played while the panel is open: refresh if it's the round on screen.
    override func didReceive(_ message: MSMessage, conversation: MSConversation) {
        super.didReceive(message, conversation: conversation)
        guard let url = message.url,
              case .success(let payload) = BubbleCodec.decode(url),
              payload.round.roundID == model.session?.round.roundID else { return }
        load(message)
    }

    override func willTransition(to presentationStyle: MSMessagesAppPresentationStyle) {
        super.willTransition(to: presentationStyle)
        model.isExpanded = presentationStyle == .expanded
    }

    // MARK: - Reading

    private func load(_ message: MSMessage?) {
        guard let message, let url = message.url else {
            model.showHome()
            return
        }
        switch BubbleCodec.decode(url) {
        case .success(let payload):
            model.open(payload)
            ThreadResolver.remember(message.session, roundID: payload.round.roundID, threadID: payload.round.threadID)
        case .failure(let error):
            model.showError(error)
        }
    }

    // MARK: - Sending

    /// Sends right away (the person just tapped something, which Messages requires).
    private func send(_ payload: BubblePayload, summary: String) -> Bool {
        guard let conversation = activeConversation else { return false }
        let round = payload.round
        let session = ThreadResolver.session(roundID: round.roundID, threadID: round.threadID)
            ?? sessionOfSelectedMessage(conversation, roundID: round.roundID)
        guard let message = BubbleBuilder.message(for: payload, session: session, summary: summary) else {
            return false   // too big or failed to encode
        }
        conversation.send(message) { error in
            guard error != nil else { return }
            DispatchQueue.main.async {
                conversation.insert(message, completionHandler: nil)   // fall back to the compose field
            }
        }
        ThreadResolver.remember(message.session, roundID: round.roundID, threadID: round.threadID)
        if let fingerprint = model.fingerprint {
            ThreadResolver.link(fingerprint: fingerprint, to: round.threadID)
        }
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["hf.host.fallback.\(round.day)"]
        )
        return true
    }

    private func sessionOfSelectedMessage(_ conversation: MSConversation, roundID: String) -> MSSession? {
        guard let selected = conversation.selectedMessage,
              let url = selected.url,
              case .success(let payload) = BubbleCodec.decode(url),
              payload.round.roundID == roundID else { return nil }
        return selected.session
    }
}
