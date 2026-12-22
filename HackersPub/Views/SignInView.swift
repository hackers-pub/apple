import SwiftUI

struct SignInView: View {
    private enum Field {
        case username
        case code
    }

    private static let formMaximumWidth: CGFloat = 440
    /// The server accepts one request a minute for an account.
    private static let resendDelay: Duration = .seconds(60)

    @Environment(AuthManager.self) private var authManager
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var username = ""
    @State private var verificationCode = ""
    /// Set once a code has been requested, which moves the form to its second step.
    @State private var loginToken: String?
    @State private var canResend = false
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var passkeySignInTaskOwner = PasskeyTaskOwner()
    @FocusState private var focusedField: Field?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    Image(.logo)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 120, height: 120)
                        .accessibilityHidden(true)

                    Text(NSLocalizedString("signIn.title", comment: "App title on sign in screen"))
                        .font(.largeTitle)
                        .bold()

                    if let errorMessage {
                        Text(errorMessage)
                            .font(.callout)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                    }

                    if loginToken == nil {
                        usernameStep
                    } else {
                        codeStep
                    }
                }
                .frame(maxWidth: Self.formMaximumWidth)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .defaultScrollAnchor(.center, for: .alignment)
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(NSLocalizedString("nav.signIn", comment: "Sign in navigation title"))
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: username) { _, _ in
                errorMessage = nil
            }
            .onDisappear {
                cancelPasskeySignIn()
            }
            .task(id: loginToken) {
                canResend = false
                guard loginToken != nil else { return }
                try? await Task.sleep(for: Self.resendDelay)
                guard !Task.isCancelled else { return }
                canResend = true
            }
        }
    }

    /// Puts the button beside its field on a phone on its side, where the keyboard leaves room for
    /// one line only. The button is then no taller than the field, which is all that scrolls into view.
    private var entryLayout: AnyLayout {
        verticalSizeClass == .compact
            ? AnyLayout(HStackLayout(spacing: 12))
            : AnyLayout(VStackLayout(spacing: 16))
    }

    private var entryButtonSize: ControlSize {
        verticalSizeClass == .compact ? .regular : .large
    }

    private var usernameStep: some View {
        VStack(spacing: 16) {
            entryLayout {
                TextField(NSLocalizedString("signIn.username", comment: "Username field placeholder"), text: $username)
                    .textFieldStyle(.roundedBorder)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.send)
                    .focused($focusedField, equals: .username)
                    .disabled(isLoading)
                    .onSubmit(requestCode)

                Button(action: requestCode) {
                    buttonLabel(NSLocalizedString("signIn.sendLink", comment: "Send sign-in link button"))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(entryButtonSize)
                .disabled(!SignInFlowPolicy.canRequestSignInLink(username: username) || isLoading)
            }

            Button {
                startPasskeySignIn()
            } label: {
                Label(
                    NSLocalizedString("signIn.passkey", comment: "Sign in with passkey button"),
                    systemImage: "person.badge.key"
                )
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .disabled(isLoading)
        }
        .controlSize(.large)
    }

    private var codeStep: some View {
        VStack(spacing: 16) {
            Text(NSLocalizedString("signIn.checkEmail", comment: "Check email instruction"))
                .font(.subheadline)
                .foregroundStyle(.secondaryText)

            entryLayout {
                TextField(
                    NSLocalizedString("signIn.verificationCode", comment: "Verification code field"),
                    text: $verificationCode
                )
                .textFieldStyle(.roundedBorder)
                .textContentType(.oneTimeCode)
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .submitLabel(.go)
                .focused($focusedField, equals: .code)
                .disabled(isLoading)
                .onSubmit(verify)

                Button(action: verify) {
                    buttonLabel(NSLocalizedString("signIn.verify", comment: "Verify button"))
                }
                .buttonStyle(.borderedProminent)
                .controlSize(entryButtonSize)
                .disabled(SignInFlowPolicy.normalizedCode(verificationCode).isEmpty || isLoading)
            }

            Button(
                NSLocalizedString("signIn.resend", comment: "Button that sends another sign-in code"),
                action: requestCode
            )
            .disabled(!canResend || isLoading)

            Button(NSLocalizedString("signIn.useDifferentUsername", comment: "Use different username button")) {
                verificationCode = ""
                loginToken = nil
                errorMessage = nil
            }
            .disabled(isLoading)
        }
        .controlSize(.large)
    }

    @ViewBuilder
    private func buttonLabel(_ title: String) -> some View {
        if isLoading {
            ProgressView()
                .frame(maxWidth: .infinity)
        } else {
            Text(title)
                .frame(maxWidth: .infinity)
        }
    }

    private func requestCode() {
        guard !isLoading else { return }
        Task { await sendSignInLink() }
    }

    private func verify() {
        guard !isLoading else { return }
        Task { await verifyCode() }
    }

    private func startPasskeySignIn() {
        passkeySignInTaskOwner.start {
            await signInWithPasskey()
        }
    }

    private func cancelPasskeySignIn() {
        passkeySignInTaskOwner.cancel()
    }

    private func sendSignInLink() async {
        let username = SignInFlowPolicy.trimmedUsername(username)
        guard !username.isEmpty else { return }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            loginToken = try await authManager.loginByUsername(
                username: username,
                verifyUrl: "\(AppOrigin.current.baseURL.absoluteString)/sign/in/{token}?code={code}"
            )
            verificationCode = ""
            focusedField = .code
        } catch {
            show(error)
        }
    }

    private func verifyCode() async {
        let code = SignInFlowPolicy.normalizedCode(verificationCode)
        guard !code.isEmpty else { return }
        guard case let .verify(token) = SignInFlowPolicy.verificationAction(loginToken: loginToken) else {
            recoverFromMissingVerificationSession()
            return
        }

        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            // The signed-in interface replaces this view on success.
            try await authManager.completeLoginChallenge(
                token: token,
                code: code,
                expectedSession: authManager.sessionIdentity
            )
        } catch {
            show(error)
        }
    }

    private func show(_ error: any Error) {
        errorMessage = (error as? AuthError)?.localizedDescription
            ?? UserFacingErrorMapper.map(error, context: .signIn).localizedDescription
    }

    private func recoverFromMissingVerificationSession() {
        loginToken = nil
        verificationCode = ""
        errorMessage = NSLocalizedString(
            "signIn.error.missingVerificationSession",
            comment: "Missing sign-in verification session error"
        )
    }

    private func signInWithPasskey() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }

        do {
            try await authManager.signInWithPasskey()
        } catch {
            guard !Task.isCancelled, PasskeyAuthorizationErrorPolicy.shouldPresent(error) else { return }
            if let error = error as? PasskeyServiceError {
                errorMessage = error.localizedDescription
            } else {
                show(error)
            }
        }
    }
}

#Preview {
    SignInView()
        .environment(AuthManager.shared)
}
