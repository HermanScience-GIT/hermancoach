import XCTest

final class PrototypeFlowTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--preview-mode", "--reset-preview"]
        app.launch()
    }

    private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ identifier: String) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Missing button: \(identifier)")
        if !button.isHittable { app.swipeUp() }
        button.tap()
    }

    func testAccountGuideScoringHistoryAndReturningWelcome() throws {
        snapshot("01-Welcome")
        tap("create-account")
        XCTAssertTrue(app.textFields["registration-name"].waitForExistence(timeout: 5))
        snapshot("02-Create-account")
        app.textFields["registration-name"].tap()
        app.textFields["registration-name"].typeText("Taylor")
        app.textFields["registration-email"].tap()
        app.textFields["registration-email"].typeText("taylor@example.com")
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        tap("send-code")
        let code = app.textFields["verification-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        snapshot("03-Verify-email")
        code.tap()
        code.typeText("000000")
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        tap("verify-account")
        XCTAssertTrue(app.staticTexts["verification-error"].exists)
        code.tap()
        code.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "123456")
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        tap("verify-account")
        XCTAssertTrue(app.buttons["open-coach"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["taylor@example.com"].waitForExistence(timeout: 5))
        snapshot("04-Returning-home")
        tap("open-coach")
        snapshot("05-Coach")
        tap("open-guide")
        snapshot("06-Guide-Me-task")
        for _ in 0..<4 {
            tap("guide-example")
            tap("guide-next")
        }
        // SwiftUI layout stacks need not become accessibility elements. Assert
        // the visible review title rather than relying on a container type.
        XCTAssertTrue(app.staticTexts["An idea.\nNow a clear prompt."].waitForExistence(timeout: 5))
        snapshot("07-Guide-Me-prompt")
        tap("Copy")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Copied'")).firstMatch.exists)
        tap("guide-next")
        let draft = app.textViews["coach-draft"]
        XCTAssertTrue(draft.waitForExistence(timeout: 5))
        XCTAssertTrue((draft.value as? String ?? "").contains("Who: You are an experienced AI productivity coach"))
        XCTAssertTrue((draft.value as? String ?? "").contains("Output: Return a table"))
        tap("score-prompt")
        XCTAssertTrue(app.staticTexts["See your structure."].waitForExistence(timeout: 5))
        // The unchanged web scorer returns 100 for the four supplied examples.
        XCTAssertTrue(app.staticTexts["100"].firstMatch.exists)
        snapshot("08-Coach-scores")
        tap("tab-library")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Open this version'")).firstMatch.exists)
        snapshot("09-Saved-prompts")
        app.terminate()
        app.launchArguments = ["--preview-mode"]
        app.launch()
        XCTAssertTrue(app.buttons["open-coach"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["taylor@example.com"].exists)
        snapshot("10-Reopened-welcome")
        tap("open-coach")
        XCTAssertTrue((app.textViews["coach-draft"].value as? String ?? "").contains("Output: Return a table"))
        tap("tab-account")
        snapshot("11-Account")
    }

    func testBackFromPartialGuideCarriesPromptAndRetainsAnswers() throws {
        tap("sample-account")
        tap("open-coach")
        tap("open-guide")
        tap("guide-example")
        tap("guide-return")
        XCTAssertTrue((app.textViews["coach-draft"].value as? String ?? "").hasPrefix("Task: Create a 5-step plan"))
        tap("open-guide")
        XCTAssertTrue((app.textViews["guide-answer"].value as? String ?? "").contains("Create a 5-step plan"))
        tap("guide-next")
        tap("guide-example")
        tap("guide-previous")
        XCTAssertTrue((app.textViews["guide-answer"].value as? String ?? "").contains("Create a 5-step plan"))
        tap("guide-next")
        XCTAssertTrue((app.textViews["guide-answer"].value as? String ?? "").contains("experienced AI productivity coach"))
    }
}

final class ConnectedAccountFlowTests: XCTestCase {
    private let origin = "http://127.0.0.1:8879"
    private let mailOrigin = "http://127.0.0.1:8880"
    private let app = XCUIApplication()

    private func json(_ path: String, method: String = "GET", body: [String: Any]? = nil, token: String? = nil, mail: Bool = false) async throws -> [String: Any] {
        var request = URLRequest(url: URL(string: (mail ? mailOrigin : origin) + path)!)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body) }
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @MainActor private func tap(_ id: String) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "Missing \(id)")
        if !button.isHittable { app.swipeUp() }
        button.tap()
    }

    @MainActor private func snapshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor func testNativeRegistrationGuideAndWebsiteSynchronization() async throws {
        continueAfterFailure = false
        let email = "native-\(UUID().uuidString.lowercased())@example.com"
        app.launchEnvironment["COACH_TEST_API_URL"] = origin
        app.launchArguments = ["--reset-connected-test"]
        app.launch()
        tap("create-account")
        app.textFields["registration-name"].tap(); app.textFields["registration-name"].typeText("Taylor")
        app.textFields["registration-email"].tap(); app.textFields["registration-email"].typeText(email)
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        tap("send-code")
        XCTAssertTrue(app.textFields["verification-code"].waitForExistence(timeout: 10))
        let mail = try await json("/test/otp?email=\(email)", mail: true)
        let code = try XCTUnwrap(mail["code"] as? String)
        app.textFields["verification-code"].tap(); app.textFields["verification-code"].typeText(code)
        if app.buttons["Done"].exists { app.buttons["Done"].tap() }
        tap("verify-account")
        XCTAssertTrue(app.buttons["open-coach"].waitForExistence(timeout: 10))
        snapshot("Connected-01-Verified-home")
        tap("open-coach"); tap("open-guide")
        for _ in 0..<4 { tap("guide-example"); tap("guide-next") }
        XCTAssertTrue(app.staticTexts["An idea.\nNow a clear prompt."].waitForExistence(timeout: 10))
        snapshot("Connected-02-Shared-Guide-Me")
        tap("guide-next"); tap("score-prompt")
        XCTAssertTrue(app.staticTexts["See your structure."].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["100"].firstMatch.exists)
        XCTAssertTrue(app.staticTexts["A strong foundation."].exists)
        snapshot("Connected-03-Server-score")

        // A second, independent website sign-in proves that registration and
        // history are server-owned rather than only retained on this iPhone.
        let challenge = try await json("/api/account/email/start", method: "POST", body: ["email": email])
        let websiteMail = try await json("/test/otp?email=\(email)", mail: true)
        let website = try await json("/api/account/email/verify", method: "POST", body: ["challengeId": challenge["challengeId"]!, "code": websiteMail["code"]!])
        let token = try XCTUnwrap(website["sessionToken"] as? String)
        let workspace = try XCTUnwrap(website["workspace"] as? [String: Any])
        let history = try XCTUnwrap(website["history"] as? [[String: Any]])
        XCTAssertEqual(history.count, 1)
        let original = try XCTUnwrap(workspace["draftText"] as? String)
        XCTAssertTrue(original.contains("Who: You are an experienced AI productivity coach"))
        let changed = original + "\n\nKeep the session focused on customer emails."
        _ = try await json("/api/account/workspace", method: "PATCH", body: ["expectedVersion": workspace["version"]!, "draftText": changed], token: token)
        // Load the website's edit on the phone, then retain its account across a
        // complete app termination/relaunch through the Keychain credential.
        app.swipeUp()
        tap("refresh-account")
        app.swipeDown()
        app.swipeDown()
        XCTAssertTrue((app.textViews["coach-draft"].value as? String ?? "").contains("Keep the session focused"))
        snapshot("Connected-04-Website-edit-on-iPhone")
        app.terminate(); app.launchArguments = []; app.launch()
        XCTAssertTrue(app.buttons["open-coach"].waitForExistence(timeout: 10))
        tap("open-coach")
        XCTAssertTrue((app.textViews["coach-draft"].value as? String ?? "").contains("Keep the session focused"))
        tap("tab-library"); snapshot("Connected-05-Shared-history")
        _ = try await json("/api/account/", method: "DELETE", token: token)
    }
}
