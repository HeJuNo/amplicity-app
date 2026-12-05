import SwiftUI

struct LoginView: View {
    @Environment(AuthStore.self) private var auth

    @State private var username = ""
    @State private var password = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color(red: 0.03, green: 0.10, blue: 0.08), Color(red: 0.06, green: 0.19, blue: 0.15)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 24) {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 56, weight: .bold))
                        .foregroundStyle(Color("Brand"))
                        .accessibilityHidden(true)

                    VStack(spacing: 6) {
                        Text("LadePilot")
                            .font(.largeTitle.bold())
                            .foregroundStyle(.white)
                        Text("Amplicity-Ladenetz")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.7))
                    }

                    VStack(spacing: 12) {
                        TextField(
                            "E-Mail",
                            text: $username,
                            prompt: Text("E-Mail").foregroundStyle(.white.opacity(0.6))
                        )
                            .textContentType(.username)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("login.email")
                            .padding(14)
                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))

                        SecureField(
                            "Passwort",
                            text: $password,
                            prompt: Text("Passwort").foregroundStyle(.white.opacity(0.6))
                        )
                            .textContentType(.password)
                            .accessibilityIdentifier("login.password")
                            .padding(14)
                            .background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                            .onSubmit(submit)
                    }
                    .foregroundStyle(.white)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.55))
                            .multilineTextAlignment(.center)
                    }

                    Button(action: submit) {
                        Group {
                            if isSubmitting {
                                ProgressView().tint(.black)
                            } else {
                                Text("Anmelden").bold()
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                    .background(Color("Brand"), in: RoundedRectangle(cornerRadius: 12))
                    .foregroundStyle(.black)
                    .disabled(!canSubmit)
                    .opacity(canSubmit ? 1 : 0.5)
                    .accessibilityIdentifier("login.submit")

                    Link("Passwort vergessen?", destination: Config.appURL.appending(path: "auth/forgot-password"))
                        .font(.footnote)
                        .tint(.white.opacity(0.8))
                }
                .padding(24)
            }
        }
    }

    private var canSubmit: Bool {
        !isSubmitting && !username.isEmpty && !password.isEmpty
    }

    private func submit() {
        guard !isSubmitting else { return }
        isSubmitting = true
        errorMessage = nil
        Task {
            defer { isSubmitting = false }
            do {
                try await auth.signIn(username: username.trimmingCharacters(in: .whitespaces), password: password)
            } catch {
                errorMessage = Self.message(for: error)
            }
        }
    }

    private static func message(for error: Error) -> String {
        if let apiError = error as? APIError, case let .http(_, message, _) = apiError,
           message == "Credentials are invalid" {
            return "E-Mail oder Passwort ist falsch."
        }
        return (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
