import Contacts
import ContactsUI
import SwiftUI
import UIKit

struct PhoneActionsView: View {
    let content: String

    @State private var contactToAdd: DetectedPhone?
    @State private var copiedNumber: String?

    private var phones: [DetectedPhone] { ContentDetector.phones(in: content) }

    var body: some View {
        if !phones.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Label("识别到电话号码", systemImage: "phone")
                    .font(.headline)

                ForEach(phones) { phone in
                    VStack(alignment: .leading, spacing: 12) {
                        Text(phone.displayNumber)
                            .font(.title3.weight(.semibold))
                            .textSelection(.enabled)

                        LazyVGrid(
                            columns: [GridItem(.flexible()), GridItem(.flexible())],
                            spacing: 10
                        ) {
                            actionButton("呼叫", systemImage: "phone.fill") {
                                open(scheme: "tel", phone: phone)
                            }
                            actionButton("信息", systemImage: "message.fill") {
                                open(scheme: "sms", phone: phone)
                            }
                            actionButton("添加联系人", systemImage: "person.crop.circle.badge.plus") {
                                contactToAdd = phone
                            }
                            actionButton(
                                copiedNumber == phone.id ? "已复制" : "复制号码",
                                systemImage: copiedNumber == phone.id ? "checkmark" : "doc.on.doc"
                            ) {
                                Pasteboard.write(phone.displayNumber)
                                copiedNumber = phone.id
                            }
                        }
                    }

                    if phone.id != phones.last?.id {
                        Divider()
                    }
                }
            }
            .padding(16)
            .liquidGlass(cornerRadius: 18)
            .sheet(item: $contactToAdd) { phone in
                ContactEditor(phone: phone)
            }
        }
    }

    private func actionButton(
        _ title: String,
        systemImage: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(.callout)
                .frame(maxWidth: .infinity)
        }
        .glassButton()
        .controlSize(.large)
    }

    private func open(scheme: String, phone: DetectedPhone) {
        guard let url = URL(string: "\(scheme):\(phone.dialableNumber)") else { return }
        UIApplication.shared.open(url)
    }
}

private struct ContactEditor: UIViewControllerRepresentable {
    let phone: DetectedPhone

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UINavigationController {
        let contact = CNMutableContact()
        contact.givenName = phone.suggestedName ?? ""
        contact.phoneNumbers = [
            CNLabeledValue(
                label: CNLabelPhoneNumberMobile,
                value: CNPhoneNumber(stringValue: phone.displayNumber)
            )
        ]

        let editor = CNContactViewController(forNewContact: contact)
        editor.contactStore = CNContactStore()
        editor.delegate = context.coordinator
        return UINavigationController(rootViewController: editor)
    }

    func updateUIViewController(_ uiViewController: UINavigationController, context: Context) {}

    final class Coordinator: NSObject, CNContactViewControllerDelegate {
        func contactViewController(
            _ viewController: CNContactViewController,
            didCompleteWith contact: CNContact?
        ) {
            viewController.dismiss(animated: true)
        }
    }
}
