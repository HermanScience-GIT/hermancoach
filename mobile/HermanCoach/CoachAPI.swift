import Foundation
import Security

struct RemoteAccount: Decodable {
    let id: String
    let email: String
    let name: String
    let emailVerified: Bool
    let productUpdates: Bool
    let contestEntered: Bool
}
struct RemoteWorkspace: Codable {
    let draftText: String
    let guide: GuideDraft
    let version: Int
    let score: PromptScore?
    let scoredPrompt: String?
}
struct AccountSnapshot: Decodable {
    let account: RemoteAccount
    let workspace: RemoteWorkspace
    let history: [SavedPrompt]
    let sessionToken: String?
}
struct EmailChallenge: Decodable { let challengeId: String; let expiresIn: Int }
struct Announcement: Decodable {
    var title = "A little practice. A clearer prompt."
    var body = "Explore practical ways to put HermanScience tools to work."
    var url = "https://hermanscience.com"
}
struct PublicConfiguration: Decodable {
    let accountApiVersion: String?
    let environment: String
    let announcement: Announcement
}
struct APIAcknowledgement: Decodable { let ok: Bool }
struct CoachAPIError: LocalizedError {
    let status: Int
    let message: String
    var errorDescription: String? { message }
}

final class CoachAPI {
    let baseURL: URL
    let expectedEnvironment: String
    private let session: URLSession
    static var previewMode: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--preview-mode")
        #else
        false
        #endif
    }

    init() {
        var origin = Bundle.main.object(forInfoDictionaryKey: "CoachAPIBaseURL") as? String ?? ""
        var expected = Bundle.main.object(forInfoDictionaryKey: "CoachEnvironment") as? String ?? "production"
        #if DEBUG
        if let testOrigin = ProcessInfo.processInfo.environment["COACH_TEST_API_URL"],
           let url = URL(string: testOrigin), ["127.0.0.1", "localhost"].contains(url.host ?? ""), url.scheme == "http" {
            origin = testOrigin
            expected = "integration"
        }
        #endif
        // No server URL is accepted from a user-entered code or link.
        baseURL = URL(string: origin) ?? URL(string: "https://unconfigured.invalid")!
        expectedEnvironment = expected
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        configuration.timeoutIntervalForResource = 30
        configuration.httpCookieStorage = nil
        session = URLSession(configuration: configuration)
    }

    func request<T: Decodable>(_ path: String, method: String = "GET", token: String? = nil, body: [String: Any]? = nil) async throws -> T {
        guard let url = URL(string: path, relativeTo: baseURL), url.host == baseURL.host,
              url.scheme == "https" || (url.scheme == "http" && ["127.0.0.1", "localhost"].contains(url.host ?? "")) else {
            throw CoachAPIError(status: 0, message: "This build does not have a valid Herman Coach service address.")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw CoachAPIError(status: 0, message: "Herman Coach returned an unreadable response.") }
        guard (200..<300).contains(response.statusCode) else {
            let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            throw CoachAPIError(status: response.statusCode, message: payload?["error"] as? String ?? "Herman Coach is unavailable. Please try again.")
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: text) { return date }
            throw CoachAPIError(status: 0, message: "The service returned an unreadable date.")
        }
        return try decoder.decode(T.self, from: data)
    }
}

enum SessionVault {
    private static func query(_ origin: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "com.hermanscience.coach.session",
         kSecAttrAccount as String: origin]
    }
    static func read(origin: String) -> String? {
        var request = query(origin)
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        guard SecItemCopyMatching(request as CFDictionary, &item) == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    static func save(_ token: String, origin: String) throws {
        var request = query(origin)
        let value = Data(token.utf8)
        let status = SecItemUpdate(request as CFDictionary, [kSecValueData as String: value] as CFDictionary)
        if status == errSecSuccess { return }
        guard status == errSecItemNotFound else { throw CoachAPIError(status: 0, message: "Your iPhone could not securely save this sign-in.") }
        request[kSecValueData as String] = value
        request[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        guard SecItemAdd(request as CFDictionary, nil) == errSecSuccess else { throw CoachAPIError(status: 0, message: "Your iPhone could not securely save this sign-in.") }
    }
    static func remove(origin: String) { SecItemDelete(query(origin) as CFDictionary) }
}
