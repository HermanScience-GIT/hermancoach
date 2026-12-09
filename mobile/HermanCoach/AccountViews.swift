import SwiftUI

struct RegistrationView: View {
    @EnvironmentObject private var store: CoachStore
    @Environment(\.dismiss) private var dismiss
    let signingIn: Bool
    @State private var name = ""
    @State private var email = ""
    @State private var updates = false
    @State private var verifying = false
    @State private var code = ""
    @State private var error: String?
    @State private var resent = false
    @State private var pending = false
    @State private var challengeId: String?
    @State private var showLegacy = false
    @State private var legacyCode = ""
    @FocusState private var focused: Field?
    private enum Field { case name, email, code }

    private var validEmail: Bool {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#, options: .regularExpression) != nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Eyebrow(text: "Herman Coach · Free account")
                    if showLegacy { legacy } else if verifying { verification } else { registration }
                    if let error { Text(error).font(.footnote).foregroundStyle(.red).accessibilityIdentifier("verification-error") }
                }
                .padding(24)
                .padding(.top, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(verifying ? "Verify your email" : signingIn ? "Welcome back" : "Create your account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { focused = nil } }
            }
            .background(.white)
            .disabled(pending)
            .interactiveDismissDisabled(pending)
        }
    }

    private var registration: some View {
        Group {
            Text(signingIn ? "Pick up where\nyou left off." : "Your progress.\nYour possibilities.")
                .font(Brand.title(30)).tracking(-0.6)
            Text(signingIn ? "Sign in with the email you used on the website or in the app." : "Save your prompts and coaching progress in one place. Use the same account on iPhone and the web.")
                .font(.subheadline).foregroundStyle(Brand.muted).lineSpacing(3)
            if !signingIn {
                VStack(alignment: .leading, spacing: 8) {
                    Text("First name").font(Brand.heading(14))
                    TextField("What should we call you?", text: $name)
                        .textContentType(.givenName).focused($focused, equals: .name)
                        .accountField().accessibilityIdentifier("registration-name")
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Email address").font(Brand.heading(14))
                TextField("you@example.com", text: $email)
                    .keyboardType(.emailAddress).textContentType(.emailAddress)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .focused($focused, equals: .email).accountField()
                    .accessibilityIdentifier("registration-email")
            }
            if !signingIn {
                Toggle(isOn: $updates) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Keep me in the loop").font(Brand.heading(14))
                        Text("Email me occasional HermanScience product news and updates. Optional.")
                            .font(.caption).foregroundStyle(Brand.muted)
                    }
                }.tint(Brand.link).accessibilityIdentifier("product-updates")
            }
            Button {
                focused = nil
                Task { await send() }
            } label: {
                HStack { if pending { ProgressView() }; Text(pending ? "Requesting code…" : "Continue with email"); Image(systemName: "arrow.right") }
            }
            .buttonStyle(CyanButton())
            .disabled(!validEmail || (!signingIn && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
            .accessibilityIdentifier("send-code")
            Label("No password to remember.", systemImage: "lock.shield")
                .font(.footnote).foregroundStyle(Brand.muted)
            if store.isDemo {
                Text("Preview only: no email is sent and no online account is created. Use 123456 on the next screen.")
                    .font(.caption).foregroundStyle(Brand.muted).lineSpacing(3)
            } else {
                Text("We’ll email a single-use code that expires in 10 minutes.")
                    .font(.caption).foregroundStyle(Brand.muted)
                Button("I have a personal coach code") { showLegacy = true; error = nil }
                    .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
                Link("Privacy and your data", destination: store.api.baseURL.appendingPathComponent("coach/privacy"))
                    .font(.caption)
            }
        }
    }

    private var verification: some View {
        Group {
            Image(systemName: "envelope.badge.shield.half.filled")
                .font(.system(size: 44, weight: .light)).foregroundStyle(Brand.link)
            Text("One small step.\nThen you’re in.").font(Brand.title(30)).tracking(-0.6)
            VStack(alignment: .leading, spacing: 8) {
                Text("Enter the six-digit verification code for").foregroundStyle(Brand.muted)
                Text(email.trimmingCharacters(in: .whitespacesAndNewlines)).font(.subheadline.weight(.semibold))
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Verification code").font(Brand.heading(14))
                TextField("000000", text: $code)
                    .font(.system(size: 28, weight: .medium, design: .monospaced))
                    .tracking(9).keyboardType(.numberPad).textContentType(.oneTimeCode)
                    .focused($focused, equals: .code).accountField()
                    .accessibilityIdentifier("verification-code")
                    .onChange(of: code) { _, value in
                        code = String(value.filter(\.isNumber).prefix(6))
                        error = nil
                    }
            }
            Button("Verify and continue") {
                focused = nil
                Task {
                    guard let challengeId else { return }
                    pending = true; error = nil
                    defer { pending = false }
                    do {
                        try await store.verifyEmail(challenge: challengeId, code: code, email: email,
                            name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "there" : name.trimmingCharacters(in: .whitespacesAndNewlines), updates: updates)
                    } catch { self.error = error.localizedDescription }
                }
            }
            .buttonStyle(CyanButton()).disabled(code.count != 6)
            .accessibilityIdentifier("verify-account")
            HStack {
                Button("Change email") { verifying = false; code = ""; error = nil }
                Spacer()
                Button(resent ? "Request another code" : "Resend code") { Task { await send(); resent = true } }
            }.font(.subheadline).frame(minHeight: 44)
            Text(store.isDemo ? "Preview code: 123456. No email is sent in preview mode." : "Check your inbox and spam folder. Each new code replaces the previous code.")
                .font(.footnote).foregroundStyle(Brand.muted)
                .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                .background(Brand.pale, in: RoundedRectangle(cornerRadius: 13))
        }
    }

    private func send() async {
        pending = true; error = nil
        defer { pending = false }
        do {
            let result = try await store.startEmail(email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                name: signingIn ? nil : name.trimmingCharacters(in: .whitespacesAndNewlines), updates: signingIn ? nil : updates)
            challengeId = result.challengeId
            code = ""
            verifying = true
        } catch { self.error = error.localizedDescription }
    }

    private var legacy: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text("Your coach.\nAlready here.").font(Brand.title(30))
            Text("Paste the personal coach code or link from your Herman Coach email.")
                .font(.subheadline).foregroundStyle(Brand.muted)
            TextField("Personal coach code or link", text: $legacyCode)
                .textInputAutocapitalization(.never).autocorrectionDisabled().accountField().privacySensitive()
            Button("Connect my coach") {
                Task {
                    pending = true; error = nil
                    defer { pending = false }
                    do { try await store.useLegacyCode(legacyCode) }
                    catch { self.error = error.localizedDescription }
                }
            }.buttonStyle(CyanButton()).disabled(legacyCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Use email instead") { showLegacy = false; error = nil }
        }
    }
}

struct AccountView: View {
    @EnvironmentObject private var store: CoachStore
    @State private var deleting = false
    @State private var signingOut = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 25) {
                Eyebrow(text: "Your account")
                Text("A place for\nyour progress.").font(Brand.title(30)).tracking(-0.6)
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 14) {
                        Image(systemName: "person.crop.circle").font(.system(size: 42, weight: .light)).foregroundStyle(Brand.link)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(store.account?.name ?? "").font(Brand.heading())
                            Text(store.account?.email ?? "").font(.subheadline).foregroundStyle(Brand.muted)
                        }
                    }
                    Label(store.isDemo ? "Email verified · Preview account" : store.account?.emailVerified == true ? "Email verified" : "Email confirmation pending", systemImage: "checkmark.seal")
                        .font(.caption).foregroundStyle(Brand.link)
                }.coachCard(Brand.pale)
                VStack(alignment: .leading, spacing: 12) {
                    Text("Your prompts, wherever you are.").font(Brand.heading(18))
                    Text(store.isDemo ? "This preview saves your drafts on this simulator." : "Your drafts and coaching history share the same account on iPhone and the web. Save your changes before switching devices.")
                        .font(.subheadline).foregroundStyle(Brand.muted).lineSpacing(3)
                }
                Divider()
                Toggle(isOn: Binding(get: { store.account?.productUpdates ?? false }, set: { store.setProductUpdates($0) })) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Product updates by email").font(Brand.heading(15))
                        Text("Optional. Change your mind anytime.").font(.caption).foregroundStyle(Brand.muted)
                    }
                }.tint(Brand.link)
                Button("Sign out") { signingOut = true }.buttonStyle(OutlineButton()).accessibilityIdentifier("sign-out")
                if !store.isDemo {
                    Link("Privacy and your data", destination: store.api.baseURL.appendingPathComponent("coach/privacy"))
                    Link("Help from HermanScience", destination: URL(string: "https://hermanscience.com")!)
                }
                Button(store.isDemo ? "Delete preview account" : "Delete account", role: .destructive) { deleting = true }
                    .font(.subheadline).frame(maxWidth: .infinity, minHeight: 44)
            }.padding(24)
        }
        .confirmationDialog("Sign out of Herman Coach?", isPresented: $signingOut, titleVisibility: .visible) {
            Button("Sign out") { store.signOut() }
            Button("Cancel", role: .cancel) { }
        } message: { Text(store.isDemo ? "Your saved preview prompts stay on this simulator." : "Saved prompts stay in your account. Unsaved changes on this iPhone will be discarded. Sign in with the same email to return.") }
        .confirmationDialog(store.isDemo ? "Delete this preview account?" : "Permanently delete your account?", isPresented: $deleting, titleVisibility: .visible) {
            Button("Delete account and prompts", role: .destructive) { store.deleteAccount() }
            Button("Cancel", role: .cancel) { }
        } message: { Text(store.isDemo ? "This removes only the preview account on this simulator." : "This permanently removes your account, saved prompts, coaching history, and any linked contest entry from Herman Coach on all devices. This cannot be undone.") }
    }
}
