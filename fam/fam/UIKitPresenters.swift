import Contacts
import ContactsUI
import Messages
import MessageUI
import UIKit

/// Contacts and Messages pickers behave best when presented from UIKit directly
/// (embedding them in a SwiftUI sheet shows a blank screen on some iOS versions).
@MainActor
enum Presenter {
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController { top = presented }
        return top
    }
}

/// Multi-select family members. No Contacts permission needed: the system picker only
/// hands back what the person taps.
@MainActor
final class ContactPickerPresenter: NSObject, CNContactPickerDelegate {
    struct Picked: Codable, Hashable {
        let name: String
        let handle: String     // phone number (or email) used as an iMessage recipient
    }

    private static var current: ContactPickerPresenter?
    private let completion: ([Picked]) -> Void

    private init(completion: @escaping ([Picked]) -> Void) {
        self.completion = completion
    }

    static func present(completion: @escaping ([Picked]) -> Void) {
        let presenter = ContactPickerPresenter(completion: completion)
        current = presenter
        let picker = CNContactPickerViewController()
        picker.delegate = presenter
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey, CNContactEmailAddressesKey]
        picker.predicateForEnablingContact = NSPredicate(format: "phoneNumbers.@count > 0 OR emailAddresses.@count > 0")
        Presenter.topViewController()?.present(picker, animated: true)
    }

    nonisolated func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
        let picked: [Picked] = contacts.compactMap { contact in
            let name = CNContactFormatter.string(from: contact, style: .fullName) ?? contact.givenName
            if let phone = contact.phoneNumbers.first?.value.stringValue {
                return Picked(name: name, handle: phone)
            }
            if let email = contact.emailAddresses.first.map({ $0.value as String }) {
                return Picked(name: name, handle: email)
            }
            return nil
        }
        Task { @MainActor in
            ContactPickerPresenter.current?.completion(picked)
            ContactPickerPresenter.current = nil
        }
    }

    nonisolated func contactPickerDidCancel(_ picker: CNContactPickerViewController) {
        Task { @MainActor in ContactPickerPresenter.current = nil }
    }
}

/// The send sheet with the family pre-filled and the game bubble attached.
@MainActor
final class MessageComposePresenter: NSObject, MFMessageComposeViewControllerDelegate {
    private static var current: MessageComposePresenter?
    private let completion: (Bool) -> Void

    private init(completion: @escaping (Bool) -> Void) {
        self.completion = completion
    }

    static var canSend: Bool { MFMessageComposeViewController.canSendText() }

    static func present(recipients: [String], message: MSMessage, completion: @escaping (Bool) -> Void) {
        guard canSend else {
            completion(false)
            return
        }
        let presenter = MessageComposePresenter(completion: completion)
        current = presenter
        let composer = MFMessageComposeViewController()
        composer.messageComposeDelegate = presenter
        composer.recipients = recipients
        composer.message = message
        Presenter.topViewController()?.present(composer, animated: true)
    }

    nonisolated func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                                  didFinishWith result: MessageComposeResult) {
        let sent = result == .sent
        Task { @MainActor in
            controller.dismiss(animated: true)
            MessageComposePresenter.current?.completion(sent)
            MessageComposePresenter.current = nil
        }
    }
}
