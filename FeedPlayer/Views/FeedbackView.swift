import SwiftUI
import UIKit

/// More > Send us feedback: a message and an optional email address, sent as
/// plain text through Web3Forms, which forwards it to Hashevaynu's inbox.
/// The inbox address lives in the Web3Forms account, never in the app; the app
/// only has the form's access key (FeedbackFormKey in project.yml).
struct FeedbackView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    @State private var message = ""
    @State private var email = ""
    @State private var sending = false
    @State private var failed = false
    @FocusState private var focus: Field?

    private enum Field { case message, email }

    private var trimmedMessage: String { message.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var emailLooksOK: Bool {
        let e = email.trimmingCharacters(in: .whitespaces)
        return e.isEmpty || (e.contains("@") && e.contains(".") && !e.contains(" "))
    }

    var body: some View {
        Form {
            Section {
                TextEditor(text: $message)
                    .frame(minHeight: 160)
                    .focused($focus, equals: .message)
                    .overlay(alignment: .topLeading) {
                        if message.isEmpty {
                            Text("Ideas, bugs or requests")
                                .foregroundStyle(Color.appSecondary)
                                .padding(.top, 8).padding(.leading, 5)
                                .allowsHitTesting(false)
                        }
                    }
                    .accessibilityLabel("Message")
            } header: {
                Text("Message").foregroundStyle(Color.appSecondary)
            }

            Section {
                TextField("you@example.com", text: $email)
                    .keyboardType(.emailAddress)
                    .textContentType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .email)
                    .accessibilityLabel("Your email, optional")
            } header: {
                Text("Your email (optional)").foregroundStyle(Color.appSecondary)
            } footer: {
                Text(emailLooksOK ? "Only if you'd like a reply." : "That email doesn't look right.")
                    .foregroundStyle(emailLooksOK ? Color.appSecondary : Color.red)
            }

            Section {
                Button {
                    Task { await send() }
                } label: {
                    HStack {
                        Spacer()
                        if sending { ProgressView().tint(.white) } else { Text("Send").font(.headline) }
                        Spacer()
                    }
                    .frame(minHeight: 44)
                }
                .listRowBackground(canSend ? Color.appBlueFill : Color.appBlueFill.opacity(0.4))
                .foregroundStyle(.white)
                .disabled(!canSend)
            } footer: {
                if failed {
                    Text("Couldn't send. Check your connection and try again.").foregroundStyle(.red)
                } else if !FeedbackSender.isConfigured {
                    Text("Feedback isn't set up in this build yet.").foregroundStyle(Color.appSecondary)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .appBackground()
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Send us feedback")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { focus = .message }
    }

    private var canSend: Bool { !trimmedMessage.isEmpty && emailLooksOK && !sending && FeedbackSender.isConfigured }

    private func send() async {
        sending = true
        failed = false
        let ok = await FeedbackSender.send(message: trimmedMessage,
                                           email: email.trimmingCharacters(in: .whitespaces))
        sending = false
        if ok {
            toasts.show("Thanks! Your feedback was sent.", symbol: "checkmark.circle.fill")
            dismiss()
        } else {
            failed = true
        }
    }
}

enum FeedbackSender {
    static let endpoint = URL(string: "https://api.web3forms.com/submit")!

    static var accessKey: String? {
        guard let key = Bundle.main.object(forInfoDictionaryKey: "FeedbackFormKey") as? String else { return nil }
        let k = key.trimmingCharacters(in: .whitespaces)
        return UUID(uuidString: k) == nil ? nil : k
    }

    static var isConfigured: Bool { accessKey != nil }

    /// Sends the message as plain text. The app version and device model help
    /// with bug reports; nothing else about the listener is sent.
    static func send(message: String, email: String) async -> Bool {
        guard let accessKey else { return false }
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        let device = await MainActor.run { "\(UIDevice.current.model), iOS \(UIDevice.current.systemVersion)" }
        var body: [String: String] = [
            "access_key": accessKey,
            "subject": "Hashevaynu app feedback",
            "from_name": "Hashevaynu app",
            "message": message,
            "app_version": version,
            "device": device,
        ]
        if !email.isEmpty { body["email"] = email; body["replyto"] = email }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        return json["success"] as? Bool == true
    }
}
