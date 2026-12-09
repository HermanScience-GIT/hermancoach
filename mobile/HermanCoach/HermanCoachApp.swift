import SwiftUI

@main struct HermanCoachApp: App {
    @StateObject private var store = CoachStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .tint(Brand.link)
                .preferredColorScheme(.light)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var store: CoachStore
    @Environment(\.scenePhase) private var phase
    @State private var backgrounded = false

    var body: some View {
        VStack(spacing: 0) {
            if store.screen != .guide { BrandHeader(environment: store.environmentTitle) }
            Group {
                switch store.screen {
                case .home: WelcomeView()
                case .coach: CoachView()
                case .library: LibraryView()
                case .account: AccountView()
                case .guide: GuideView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if store.account != nil && store.screen != .guide { navigation }
        }
        .background(.white)
        .foregroundStyle(Brand.ink)
        .disabled(store.syncing)
        .overlay {
            if store.syncing {
                ZStack {
                    Color.black.opacity(0.08).ignoresSafeArea()
                    ProgressView(store.scoring ? "Scoring and saving…" : "Updating your account…")
                        .padding(24).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20))
                }
            }
        }
        .task { await store.restore() }
        .sheet(isPresented: $store.showRegistration) {
            RegistrationView(signingIn: store.signingIn)
                .environmentObject(store)
        }
        .alert("Herman Coach", isPresented: Binding(get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            Button("OK") { store.message = nil }
        } message: { Text(store.message ?? "") }
        .onChange(of: phase) { _, phase in
            if phase == .background { backgrounded = true }
            if phase == .active && backgrounded {
                // Welcome and the latest update appear each time the app is reopened.
                store.screen = .home
                backgrounded = false
            }
        }
    }

    private var navigation: some View {
        HStack(spacing: 0) {
            ForEach([Screen.home, .coach, .library, .account], id: \.self) { screen in
                Button {
                    store.screen = screen
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: screen.icon)
                            .font(.system(size: 20, weight: store.screen == screen ? .semibold : .regular))
                        Text(screen.title).font(.system(size: 10, weight: store.screen == screen ? .semibold : .regular))
                    }
                    .foregroundStyle(store.screen == screen ? Brand.link : Brand.muted)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("tab-\(screen.rawValue)")
                .accessibilityAddTraits(store.screen == screen ? [.isSelected] : [])
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 7)
        .background(.white)
        .overlay(alignment: .top) { Brand.line.frame(height: 0.5) }
    }
}

struct WelcomeView: View {
    @EnvironmentObject private var store: CoachStore
    @State private var showUpdate = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 25) {
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: store.account == nil ? "Your personal prompt coach" : "Welcome back, \(store.account?.name ?? "")")
                    Text(store.account == nil ? "A little practice.\nA better prompt." : "Your next great\nprompt starts here.")
                        .font(Brand.title(32))
                        .tracking(-0.9)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Build confidence with AI, one prompt at a time.")
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 15)

                updateCard

                if let account = store.account {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 22))
                            .frame(width: 43, height: 43)
                            .background(Brand.pale, in: Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text("You’re signed in").font(Brand.heading(15))
                            Text(account.email).font(.caption).foregroundStyle(Brand.muted)
                        }
                        Spacer(minLength: 0)
                        Button { store.screen = .account } label: {
                            Image(systemName: "chevron.right").frame(width: 38, height: 44)
                        }.accessibilityLabel("View your account")
                    }
                    VStack(spacing: 13) {
                        Button { store.screen = .coach } label: {
                            HStack { Text("Let’s work on a prompt"); Image(systemName: "arrow.right") }
                        }.buttonStyle(CyanButton()).accessibilityIdentifier("open-coach")
                        Button { store.screen = .guide } label: {
                            Label("Start with Guide Me", systemImage: "sparkles")
                        }.buttonStyle(OutlineButton()).accessibilityIdentifier("home-guide")
                    }
                } else {
                    VStack(spacing: 13) {
                        Button("Create your free account") {
                            store.signingIn = false
                            store.showRegistration = true
                        }.buttonStyle(CyanButton()).accessibilityIdentifier("create-account")
                        Button("I already have an account") {
                            store.signingIn = true
                            store.showRegistration = true
                        }.buttonStyle(OutlineButton())
                        if store.isDemo { Button("Explore a sample account") { store.sampleAccount() }
                            .font(.subheadline)
                            .padding(.top, 3)
                            .accessibilityIdentifier("sample-account")
                        }
                    }
                }
                Text(store.isDemo ? "Interactive preview · Accounts and prompts stay on this simulator." : "One account for your prompts, on iPhone and the web.")
                    .font(.caption2)
                    .foregroundStyle(Brand.muted)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .sheet(isPresented: $showUpdate) { UpdateView() }
    }

    private var updateCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Eyebrow(text: "Latest from HermanScience")
                Spacer(minLength: 4)
                Image(systemName: "sparkles").foregroundStyle(Brand.link)
            }
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(store.isDemo ? "Your tools.\nBetter connected." : store.announcement.title)
                        .font(Brand.title(23))
                        .tracking(-0.5)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(store.isDemo ? "Meet the HermanEngage\nMCP connector." : store.announcement.body)
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                ZStack {
                    Circle().fill(.white.opacity(0.65)).frame(width: 84, height: 84)
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 45, weight: .light))
                        .foregroundStyle(Brand.link)
                }.accessibilityHidden(true)
            }
            HStack {
                Button { showUpdate = true } label: {
                    HStack(spacing: 8) {
                        Text("Explore the update").font(.subheadline.weight(.semibold))
                        Image(systemName: "arrow.up.right").font(.caption.weight(.bold))
                    }.frame(minHeight: 32)
                }.accessibilityIdentifier("open-update")
                Spacer()
                if store.isDemo { Text("Sample update").font(.system(size: 10)).foregroundStyle(Brand.muted) }
            }
        }
        .coachCard(Brand.pale)
    }
}

struct UpdateView: View {
    @EnvironmentObject private var store: CoachStore
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Eyebrow(text: "From HermanScience")
                    Image(systemName: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 65, weight: .light)).foregroundStyle(Brand.link).padding(.vertical, 12)
                    Text(store.isDemo ? "Your tools.\nBetter connected." : store.announcement.title).font(Brand.title(32))
                    Text(store.isDemo ? "Bring audience research into your AI workspace with HermanEngage." : store.announcement.body)
                        .font(Brand.heading(20))
                    if store.isDemo { Text("This is an example of the update you’ll see when you open Herman Coach. New connectors, practical ideas, and product news can live here without interrupting your coaching.")
                        .foregroundStyle(Brand.muted).lineSpacing(5)
                    Text("Sample announcement for this design preview.")
                        .font(.footnote).foregroundStyle(Brand.muted)
                    } else if let url = URL(string: store.announcement.url), url.scheme == "https" {
                        Link("Explore this update", destination: url).buttonStyle(OutlineButton())
                    }
                    Button("Back to Herman Coach") { dismiss() }.buttonStyle(CyanButton())
                }.padding(24)
            }
            .navigationTitle("HermanScience update")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
