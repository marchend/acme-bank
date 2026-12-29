import SwiftUI

struct LoginView: View {
    private enum Field {
        case username
        case password
    }

    @EnvironmentObject private var session: Session
    @State private var username = ""
    @State private var password = ""
    @State private var errorMessage: String?
    @State private var isSigningIn = false
    @FocusState private var focus: Field?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("Acme Bank")
                    .font(.largeTitle.weight(.bold))
                    .accessibilityLabel("Acme Bank")
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("login-title")
                Text("Sign in to your accounts")
                    .padding(.top, 6)
                    .accessibilityLabel("Sign in to your accounts")
                    .accessibilityIdentifier("login-subtitle")

                caption("Username")
                TextField("", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .submitLabel(.next)
                    .focused($focus, equals: .username)
                    .onSubmit { focus = .password }
                    .modifier(FieldBox())
                    .accessibilityLabel("Username")
                    .accessibilityIdentifier("login-username")

                caption("Password")
                SecureField("", text: $password)
                    .submitLabel(.go)
                    .focused($focus, equals: .password)
                    .onSubmit(submit)
                    .modifier(FieldBox())
                    .accessibilityLabel("Password")
                    .accessibilityIdentifier("login-password")

                Button(action: submit) {
                    Text(isSigningIn ? "Signing in" : "Sign in")
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isSigningIn)
                .padding(.top, 28)
                .accessibilityLabel("Sign in")
                .accessibilityIdentifier("login-submit")

                if let message = errorMessage ?? session.notice {
                    Text(message)
                        .fontWeight(.semibold)
                        .padding(.top, 18)
                        .accessibilityLabel(message)
                        .accessibilityIdentifier("login-error")
                }
            }
            .padding(.horizontal, Theme.margin)
            .padding(.top, 72)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.paper.ignoresSafeArea())
    }

    /// The visible name of a field. Hidden from accessibility because the field
    /// itself carries the label: one element named "Username", not two.
    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .padding(.top, 26)
            .padding(.bottom, 8)
            .accessibilityHidden(true)
    }

    private func submit() {
        guard !isSigningIn else { return }
        let name = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !password.isEmpty else {
            errorMessage = "Enter your username and password."
            return
        }
        errorMessage = nil
        isSigningIn = true
        focus = nil
        Task {
            do {
                try await session.signIn(username: name, password: password)
            } catch {
                errorMessage = error.displayMessage
                password = ""
            }
            isSigningIn = false
        }
    }
}

/// A black one-point box around a text field.
private struct FieldBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.body)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 48)
            .overlay(Rectangle().stroke(Theme.ink, lineWidth: 1))
    }
}
