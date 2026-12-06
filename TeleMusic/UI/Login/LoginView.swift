import SwiftUI

/// Telegram sign-in: API keys, phone number, code, then the 2FA password if there is one.
struct LoginView: View {
    var onReady: (() -> Void)? = nil

    @EnvironmentObject private var telegram: TelegramService
    @State private var apiId = ""
    @State private var apiHash = ""
    @State private var phone = ""
    @State private var code = ""
    @State private var password = ""
    @State private var email = ""
    @State private var localError: String?

    var body: some View {
        Form {
            switch telegram.step {
            case .needsKeys: keysStep
            case .connecting: connectingStep
            case .phone: phoneStep
            case .code(let info): codeStep(info)
            case .password(let hint): passwordStep(hint)
            case .email: emailStep
            case .emailCode(let pattern): emailCodeStep(pattern)
            case .unsupported(let message): unsupportedStep(message)
            case .storageBlocked:
                Button("Retry") { telegram.startIfPossible() }
                Button("Use Different API Keys") { telegram.changeKeys() }
            case .ready: readyStep
            }

            if let error = localError ?? telegram.lastError {
                Section {
                    Text(error).foregroundColor(.red)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Telegram")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(telegram.busy)
        .animation(.default, value: telegram.step)
    }

    // MARK: Steps

    private var keysStep: some View {
        Group {
            Section {
                TextField("API ID", text: $apiId)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                TextField("API Hash", text: $apiHash)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(.body, design: .monospaced))
            } header: {
                Text("Telegram API")
            } footer: {
                Text("Get your own API ID and hash for free at my.telegram.org → API Development Tools. They identify this app, not your account; you'll still sign in with your phone number next. They're stored on this phone only.")
            }
            Section {
                Button("Continue") {
                    localError = nil
                    guard let id = Int(apiId.trimmingCharacters(in: .whitespaces)), id > 0 else {
                        localError = "Enter a valid API ID (numbers only)."
                        return
                    }
                    let hash = apiHash.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !hash.isEmpty else {
                        localError = "Enter your API hash."
                        return
                    }
                    telegram.saveKeys(apiId: id, apiHash: hash)
                }
                .fontWeight(.semibold)
            }
        }
    }

    private var connectingStep: some View {
        Section {
            HStack(spacing: 12) {
                ProgressView()
                Text(telegram.connection.isEmpty ? "Connecting to Telegram…" : telegram.connection)
                    .foregroundColor(.secondaryText)
            }
        }
    }

    private var phoneStep: some View {
        Group {
            Section {
                TextField("+964 770 000 0000", text: $phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
            } header: {
                Text("Phone Number")
            } footer: {
                Text("Your Telegram phone number with the country code.")
            }
            Section {
                submitButton("Next") { await telegram.submitPhone(phone) }
                Button("Use Different API Keys", role: .destructive) { telegram.changeKeys() }
            }
        }
    }

    private func codeStep(_ info: String) -> some View {
        Group {
            Section {
                TextField("Code", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
            } header: {
                Text("Login Code")
            } footer: {
                Text(info)
            }
            Section {
                submitButton("Sign In") { await telegram.submitCode(code) }
                Button("Send the Code Again") { Task { await telegram.resendCode() } }
                Button("Use Another Number") { telegram.logOut() }
            }
        }
    }

    private func passwordStep(_ hint: String) -> some View {
        Group {
            Section {
                SecureField("Password", text: $password)
                    .textContentType(.password)
            } header: {
                Text("Two-Step Verification")
            } footer: {
                Text(hint.isEmpty ? "Your account has a cloud password." : "Hint: \(hint)")
            }
            Section {
                submitButton("Sign In") { await telegram.submitPassword(password) }
                Button("Use Another Number") { telegram.logOut() }
            }
        }
    }

    private var emailStep: some View {
        Group {
            Section {
                TextField("Email", text: $email)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
            } header: {
                Text("Login Email")
            } footer: {
                Text("Telegram asks for an email address to send login codes to.")
            }
            Section {
                submitButton("Next") { await telegram.submitEmail(email) }
                Button("Use Another Number") { telegram.logOut() }
            }
        }
    }

    private func emailCodeStep(_ pattern: String) -> some View {
        Group {
            Section {
                TextField("Code", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
            } header: {
                Text("Email Code")
            } footer: {
                Text(pattern.isEmpty ? "Enter the code sent to your email." : "Enter the code sent to \(pattern).")
            }
            Section {
                submitButton("Sign In") { await telegram.submitEmailCode(code) }
                Button("Use Another Number") { telegram.logOut() }
            }
        }
    }

    private func unsupportedStep(_ message: String) -> some View {
        Section {
            Text(message)
            Button("Start Over") { telegram.logOut() }
        }
    }

    private var readyStep: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "checkmark.circle.fill").font(.title).foregroundColor(.green)
                VStack(alignment: .leading) {
                    Text("Signed in").font(.headline)
                    if !telegram.accountName.isEmpty {
                        Text(telegram.accountName).foregroundColor(.secondaryText)
                    }
                }
            }
            if let onReady {
                Button("Continue", action: onReady).fontWeight(.semibold)
            } else {
                NavigationLink("Choose Chats to Sync") { ChatPickerView() }
            }
        }
    }

    private func submitButton(_ title: String, action: @escaping () async -> Void) -> some View {
        Button {
            localError = nil
            Task { await action() }
        } label: {
            HStack {
                Text(title).fontWeight(.semibold)
                Spacer()
                if telegram.busy { ProgressView() }
            }
        }
    }
}

/// First launch: a short welcome, Telegram sign-in, then picking chats.
struct WelcomeFlow: View {
    var onDone: () -> Void

    @EnvironmentObject private var telegram: TelegramService
    @State private var started = false

    var body: some View {
        NavigationStack {
            Group {
                if !started {
                    intro
                } else if telegram.isReady {
                    ChatPickerView(onDone: onDone)
                } else {
                    LoginView()
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button("Skip", action: onDone)
                            }
                        }
                }
            }
        }
    }

    private var intro: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "music.note")
                .font(.system(size: 54, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 110, height: 110)
                .background(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .fill(LinearGradient(colors: [Color(red: 0.98, green: 0.31, blue: 0.24), Color.accentPink],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                )
            Text("TeleMusic").font(.system(size: 34, weight: .bold))
            Text("Your music from Telegram chats and channels, in one library.")
                .font(.system(size: 17))
                .multilineTextAlignment(.center)
                .foregroundColor(.secondaryText)
                .padding(.horizontal, 40)
            Spacer()
            Button {
                started = true
                telegram.startIfPossible()
            } label: {
                Text("Connect Telegram")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.accentPink))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 24)
            Button("Not Now", action: onDone)
                .foregroundColor(.secondaryText)
                .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity)
        .background(Color.black.ignoresSafeArea())
    }
}
