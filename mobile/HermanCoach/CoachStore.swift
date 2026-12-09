import Foundation
import JavaScriptCore
import SwiftUI

enum Screen: String, CaseIterable {
    case home, coach, library, account, guide

    var title: String {
        switch self {
        case .home: "Home"
        case .coach: "Coach"
        case .library: "My prompts"
        case .account: "Account"
        case .guide: "Guide Me"
        }
    }

    var icon: String {
        switch self {
        case .home: "house"
        case .coach: "bubble.left.and.text.bubble.right"
        case .library: "square.stack"
        case .account: "person.crop.circle"
        case .guide: "sparkles"
        }
    }
}

struct PromptScore: Codable, Equatable {
    let overallScore: Int
    let whoScore: Int
    let taskScore: Int
    let contextScore: Int
    let outputScore: Int
    let headline: String
    let feedbackSummary: String
    let coachingSuggestion: CoachingSuggestion

    struct CoachingSuggestion: Codable, Equatable {
        let title: String
        let body: String
        let example: String
    }

    var dimensions: [(String, Int)] {
        [("Who", whoScore), ("Task", taskScore), ("Context", contextScore), ("Output", outputScore)]
    }
}

enum GuideField: String, CaseIterable, Codable {
    case task, who, context, output

    var title: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .task: "scope"
        case .who: "person.crop.rectangle"
        case .context: "text.bubble"
        case .output: "list.bullet.rectangle"
        }
    }
    var question: String {
        switch self {
        case .task: "What would you like\nAI to help you do?"
        case .who: "Who should AI\nact as?"
        case .context: "What should\nAI know first?"
        case .output: "What should the\nanswer look like?"
        }
    }
    var help: String {
        switch self {
        case .task: "Describe the result you want. A clear goal is the best place to start."
        case .who: "Give AI a role or perspective that fits the task."
        case .context: "Add the situation, audience, and any constraints that matter."
        case .output: "Choose the format, length, and details that would make the answer useful."
        }
    }
    var placeholder: String {
        switch self {
        case .task: "I want help with…"
        case .who: "You are an experienced…"
        case .context: "This is for…"
        case .output: "Return a…"
        }
    }
    var example: String {
        switch self {
        case .task: "Create a 5-step plan to help my team write clearer AI prompts this week."
        case .who: "You are an experienced AI productivity coach helping a sales manager."
        case .context: "My team of six is new to AI. We have 20 minutes for a training session and need practical examples for customer emails."
        case .output: "Return a table with an activity, a practical example, and a success measure for each step. Finish with three takeaways."
        }
    }
}

struct GuideDraft: Codable, Equatable {
    var task = ""
    var who = ""
    var context = ""
    var output = ""
    var step = 0

    subscript(field: GuideField) -> String {
        get {
            switch field {
            case .task: task
            case .who: who
            case .context: context
            case .output: output
            }
        }
        set {
            switch field {
            case .task: task = newValue
            case .who: who = newValue
            case .context: context = newValue
            case .output: output = newValue
            }
        }
    }

    var compiled: String {
        [GuideField.who, .task, .context, .output].compactMap { field in
            let value = self[field].trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : "\(field.title): \(value)"
        }.joined(separator: "\n\n")
    }
    var completedCount: Int {
        GuideField.allCases.filter { !self[$0].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }
}

struct SavedPrompt: Codable, Identifiable {
    var id = UUID().uuidString
    var text: String
    var score: PromptScore
    var createdAt = Date()

    var title: String {
        let task = text.components(separatedBy: "\n").first { $0.lowercased().hasPrefix("task:") }
        return task.map { String($0.dropFirst(5)).trimmingCharacters(in: .whitespaces) } ?? text
    }
}

struct PreviewAccount: Codable {
    var email: String
    var name: String
    var productUpdates = false
    var emailVerified = true
    var contestEntered = false
    var prompt = ""
    var guide = GuideDraft()
    var history: [SavedPrompt] = []
    var scoredPrompt: String?
    var score: PromptScore?
}

struct PendingDraft: Codable {
    let contactId: String
    let prompt: String
    let guide: GuideDraft
    let version: Int
}

@MainActor final class CoachStore: ObservableObject {
    @Published var screen: Screen = .home
    @Published var account: PreviewAccount? { didSet { if isDemo { persistPreview() } } }
    @Published var showRegistration = false
    @Published var signingIn = false
    @Published var message: String?
    @Published var scoring = false
    @Published var syncing = false
    @Published var dirty = false
    @Published var draftCameFromGuide = false
    @Published var announcement = Announcement()

    let isDemo = CoachAPI.previewMode
    let api = CoachAPI()
    private let defaults: UserDefaults
    private var accounts: [String: PreviewAccount] = [:]
    private let scorer: JSContext?
    private var token: String?
    private var contactId: String?
    private var version = 0
    private var restored = false
    private var configured = false
    private var scoreRequest: (text: String, id: String)?
    static let sampleEmail = "alex@example.com"
    var environmentTitle: String { isDemo ? "PREVIEW" : api.expectedEnvironment.uppercased() }
    private var pendingKey: String { "coach.pending." + api.baseURL.absoluteString }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if isDemo {
            if ProcessInfo.processInfo.arguments.contains("--reset-preview") {
                defaults.removeObject(forKey: "coach.preview.accounts")
                defaults.removeObject(forKey: "coach.preview.current")
            }
            if let data = defaults.data(forKey: "coach.preview.accounts"),
               let saved = try? JSONDecoder().decode([String: PreviewAccount].self, from: data) { accounts = saved }
            if let email = defaults.string(forKey: "coach.preview.current") { account = accounts[email] }
        }
        scorer = isDemo ? JSContext() : nil
        if let url = Bundle.main.url(forResource: "scoring", withExtension: "js"),
           let source = try? String(contentsOf: url, encoding: .utf8) {
            scorer?.evaluateScript(source.replacingOccurrences(of: "export function ", with: "function "))
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--reset-connected-test"), api.expectedEnvironment == "integration" {
            SessionVault.remove(origin: api.baseURL.absoluteString)
            defaults.removeObject(forKey: pendingKey)
        }
        #endif
    }

    var prompt: String {
        get { account?.prompt ?? "" }
        set { account?.prompt = newValue; dirty = true; persistPending() }
    }
    var guide: GuideDraft {
        get { account?.guide ?? GuideDraft() }
        set { account?.guide = newValue; dirty = true; persistPending() }
    }
    var scoreIsCurrent: Bool { account?.scoredPrompt == prompt && account?.score != nil }

    private func configuration() async throws {
        if configured { return }
        let result: PublicConfiguration = try await api.request("/api/public-config")
        guard result.accountApiVersion == "1", result.environment == api.expectedEnvironment else {
            throw CoachAPIError(status: 0, message: "This build could not confirm its Herman Coach service. Please use the matching test or production build.")
        }
        announcement = result.announcement
        configured = true
    }

    func restore() async {
        guard !isDemo, !restored else { return }
        restored = true
        syncing = true
        defer { syncing = false }
        do {
            try await configuration()
            guard let savedToken = SessionVault.read(origin: api.baseURL.absoluteString) else { return }
            token = savedToken
            let snapshot: AccountSnapshot = try await api.request("/api/account/state", token: savedToken)
            let pending = defaults.data(forKey: pendingKey).flatMap { try? JSONDecoder().decode(PendingDraft.self, from: $0) }
            apply(snapshot)
            if let pending, pending.contactId == contactId {
                account?.prompt = pending.prompt
                account?.guide = pending.guide
                version = pending.version
                dirty = true
                persistPending()
                if pending.version != snapshot.workspace.version {
                    message = "Your saved account changed on another device. Your unsaved draft is still here; copy it before refreshing from your account."
                }
            }
        } catch { handle(error) }
    }

    func startEmail(email: String, name: String?, updates: Bool?) async throws -> EmailChallenge {
        if isDemo { return EmailChallenge(challengeId: "local-preview", expiresIn: 600) }
        try await configuration()
        var body: [String: Any] = ["email": email]
        if let name { body["name"] = name }
        if let updates { body["productUpdates"] = updates }
        return try await api.request("/api/account/email/start", method: "POST", body: body)
    }

    func verifyEmail(challenge: String, code: String, email: String, name: String, updates: Bool) async throws {
        if isDemo {
            guard code == "123456" else { throw CoachAPIError(status: 401, message: "That code doesn’t match. Use 123456 in this preview.") }
            previewSignIn(email: email, name: name, updates: updates)
            return
        }
        let snapshot: AccountSnapshot = try await api.request("/api/account/email/verify", method: "POST", body: ["challengeId": challenge, "code": code])
        try finishSignIn(snapshot)
    }

    func useLegacyCode(_ input: String) async throws {
        try await configuration()
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = (trimmed.hasPrefix("https://") || trimmed.hasPrefix("http://")) ? URL(string: trimmed)?.lastPathComponent ?? "" : trimmed
        let snapshot: AccountSnapshot = try await api.request("/api/account/legacy", method: "POST", body: ["token": code])
        try finishSignIn(snapshot)
    }

    private func finishSignIn(_ snapshot: AccountSnapshot) throws {
        guard let newToken = snapshot.sessionToken else { throw CoachAPIError(status: 0, message: "Your sign-in could not be completed. Request a new code.") }
        try SessionVault.save(newToken, origin: api.baseURL.absoluteString)
        token = newToken
        apply(snapshot)
        screen = .home
        showRegistration = false
    }

    private func apply(_ snapshot: AccountSnapshot) {
        version = snapshot.workspace.version
        contactId = snapshot.account.id
        account = PreviewAccount(email: snapshot.account.email, name: snapshot.account.name,
            productUpdates: snapshot.account.productUpdates, emailVerified: snapshot.account.emailVerified,
            contestEntered: snapshot.account.contestEntered, prompt: snapshot.workspace.draftText,
            guide: snapshot.workspace.guide, history: snapshot.history,
            scoredPrompt: snapshot.workspace.scoredPrompt, score: snapshot.workspace.score)
        dirty = false
        defaults.removeObject(forKey: pendingKey)
    }

    private func saveWorkspace(prompt candidate: String, guide answers: GuideDraft) async throws {
        guard let token else { throw CoachAPIError(status: 401, message: "Sign in to save your prompt.") }
        guard candidate.utf16.count <= 2000, answers.compiled.utf16.count <= 2000 else {
            throw CoachAPIError(status: 400, message: "Keep the full prompt under 2,000 characters.")
        }
        let guideBody: [String: Any] = ["task": answers.task, "who": answers.who, "context": answers.context, "output": answers.output, "step": answers.step]
        let snapshot: AccountSnapshot = try await api.request("/api/account/workspace", method: "PATCH", token: token,
            body: ["draftText": candidate, "guide": guideBody, "expectedVersion": version])
        apply(snapshot)
    }

    func saveDraft() async {
        guard !isDemo, !syncing else { dirty = false; return }
        syncing = true
        defer { syncing = false }
        do { try await saveWorkspace(prompt: prompt, guide: guide) } catch { handle(error) }
    }

    func changeGuideStep(_ delta: Int) async {
        guard !syncing else { return }
        var next = guide
        next.step = min(max(next.step + delta, 0), 4)
        if isDemo { guide = next; return }
        syncing = true
        defer { syncing = false }
        do { try await saveWorkspace(prompt: prompt, guide: next) } catch { handle(error) }
    }

    func resetGuide() {
        if isDemo { guide = GuideDraft(); return }
        Task {
            guard !syncing else { return }
            syncing = true
            defer { syncing = false }
            do { try await saveWorkspace(prompt: prompt, guide: GuideDraft()) } catch { handle(error) }
        }
    }

    func applyGuide() {
        let draft = guide.compiled.isEmpty ? prompt : guide.compiled
        if isDemo { prompt = draft; draftCameFromGuide = true; screen = .coach; return }
        Task {
            guard !syncing else { return }
            syncing = true
            defer { syncing = false }
            do {
                try await saveWorkspace(prompt: draft, guide: guide)
                draftCameFromGuide = true
                screen = .coach
            } catch { handle(error) }
        }
    }

    func refresh(replaceDraft: Bool = false) async {
        guard !isDemo, !syncing, let token else { return }
        syncing = true
        defer { syncing = false }
        do {
            let snapshot: AccountSnapshot = try await api.request("/api/account/state", token: token)
            if !dirty || replaceDraft { apply(snapshot) }
            else { account?.history = snapshot.history; account?.productUpdates = snapshot.account.productUpdates }
        } catch { handle(error) }
    }

    func setProductUpdates(_ value: Bool) {
        if isDemo { account?.productUpdates = value; return }
        Task {
            guard !syncing, let token else { return }
            syncing = true
            defer { syncing = false }
            do {
                let snapshot: AccountSnapshot = try await api.request("/api/account/preferences", method: "PATCH", token: token, body: ["productUpdates": value])
                account?.productUpdates = snapshot.account.productUpdates
            } catch { handle(error) }
        }
    }

    func signOut() {
        if isDemo { account = nil; screen = .home; return }
        Task {
            guard !syncing, let token else { return }
            syncing = true
            defer { syncing = false }
            do {
                let _: APIAcknowledgement = try await api.request("/api/account/logout", method: "POST", token: token, body: [:])
                clearSession()
            } catch { handle(error) }
        }
    }

    func deleteAccount() {
        if isDemo {
            if let email = account?.email { accounts.removeValue(forKey: email) }
            account = nil; screen = .home; persistPreview(); return
        }
        Task {
            guard !syncing, let token else { return }
            syncing = true
            defer { syncing = false }
            do {
                let _: APIAcknowledgement = try await api.request("/api/account/", method: "DELETE", token: token)
                clearSession()
            } catch { handle(error) }
        }
    }

    func scoreDraft() async {
        let candidate = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard candidate.utf16.count >= 20, candidate.utf16.count <= 2000, !syncing, !scoring else { return }
        scoring = true
        syncing = true
        defer { scoring = false; syncing = false }
        if isDemo {
            guard let result = scorer?.objectForKeyedSubscript("scorePrompt")?.call(withArguments: [candidate]),
                  let dictionary = result.toDictionary(), let data = try? JSONSerialization.data(withJSONObject: dictionary),
                  let score = try? JSONDecoder().decode(PromptScore.self, from: data) else {
                message = "The prompt could not be scored. Please try again."; return
            }
            account?.score = score; account?.scoredPrompt = candidate; account?.prompt = candidate
            if account?.history.first?.text != candidate { account?.history.insert(SavedPrompt(text: candidate, score: score), at: 0) }
            dirty = false
        } else {
            guard let token else { message = "Sign in to score and save your prompt."; return }
            if scoreRequest?.text != candidate { scoreRequest = (candidate, UUID().uuidString) }
            do {
                let snapshot: AccountSnapshot = try await api.request("/api/account/score", method: "POST", token: token,
                    body: ["promptText": candidate, "expectedVersion": version, "requestId": scoreRequest!.id])
                apply(snapshot); scoreRequest = nil
            } catch { handle(error) }
        }
        draftCameFromGuide = false
    }

    func open(_ saved: SavedPrompt) {
        prompt = saved.text
        account?.score = saved.score
        account?.scoredPrompt = saved.text
        screen = .coach
    }

    func sampleAccount() {
        guard isDemo else { return }
        previewSignIn(email: Self.sampleEmail, name: "Alex", updates: false)
        if prompt.isEmpty { prompt = "Help me create a training plan for my sales team to get better at using AI." }
    }
    private func previewSignIn(email: String, name: String, updates: Bool) {
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        account = accounts[normalized] ?? PreviewAccount(email: normalized, name: name, productUpdates: updates)
        screen = .home; showRegistration = false
    }
    private func clearSession() {
        SessionVault.remove(origin: api.baseURL.absoluteString)
        defaults.removeObject(forKey: pendingKey)
        token = nil; contactId = nil; account = nil; dirty = false; screen = .home
    }
    private func handle(_ error: Error) {
        if (error as? CoachAPIError)?.status == 401 { clearSession() }
        message = error.localizedDescription
    }
    private func persistPending() {
        guard !isDemo, let contactId else { return }
        if let data = try? JSONEncoder().encode(PendingDraft(contactId: contactId, prompt: prompt, guide: guide, version: version)) {
            defaults.set(data, forKey: pendingKey)
        }
    }
    private func persistPreview() {
        if let account { accounts[account.email] = account; defaults.set(account.email, forKey: "coach.preview.current") }
        else { defaults.removeObject(forKey: "coach.preview.current") }
        if let data = try? JSONEncoder().encode(accounts) { defaults.set(data, forKey: "coach.preview.accounts") }
    }
}
