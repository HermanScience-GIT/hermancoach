# Herman Coach for iPhone

Native SwiftUI client for the same coaching account and PostgreSQL data as the website. iOS 17 or later. Contest entry remains on the website; creating a coaching account does not submit a contest entry.

## Run the connected test build

Open `HermanCoach.xcodeproj`, select **HermanCoach-Staging**, select your device, and Run with your signing team. Debug/Staging use `https://hermancoach-staging-staging.up.railway.app` and display **Herman Coach Test**. The test bundle keeps `com.hermanscience.coach.prototype` so it replaces the previously installed preview without taking another free-team app slot. Release uses the production origin and separate `com.hermanscience.coach` identifier. Production accounts are still disabled until a separate release decision.

Create an account with your email, then enter its emailed single-use code. Returning users sign in with the same email or an existing personal coaching code. The session is saved in this device’s Keychain; drafts awaiting save are scoped to service and account in local storage. Sign-out removes the credential and pending draft. Never put server credentials in the iPhone project.

The welcome screen always presents the current server announcement. Coach saves and scores through authenticated APIs. Guide Me has its own four-step screen, copy control, and prompt handoff into Coach. Save before switching devices; Refresh loads the saved account state. Concurrent edits return a conflict instead of silently overwriting another device. Scored revisions remain in My prompts (the latest 100 are displayed). Product-update email consent is optional and separate from account verification. Account deletion removes the shared account, prompts and linked contest entry.

## Local checks

Use an isolated PostgreSQL database named `herman_coach_test`, apply `npm run db:deploy`, then run:

```sh
INTEGRATION_DATABASE_URL=postgresql://.../herman_coach_test npm test
INTEGRATION_DATABASE_URL=postgresql://.../herman_coach_test node tools/run-account-test-server.mjs
```

The second command starts a loopback-only integration service on 8879 and controlled email fixture on 8880. It accepts only synthetic `example.com` recipients and never sends real email. ConnectedAccountFlowTests drives the real native client against this service, checks independent web-account access and edits, then tests Keychain persistence across relaunch.

```sh
xcodebuild -project mobile/HermanCoach.xcodeproj -scheme HermanCoach \
  -destination 'platform=iOS Simulator,name=Herman Coach Preview' \
  -derivedDataPath mobile/build -parallel-testing-enabled NO \
  -only-testing:HermanCoachUITests/ConnectedAccountFlowTests test CODE_SIGNING_ALLOWED=YES
```

Simulator signing must remain enabled for Keychain tests. Debug-only `--preview-mode` restores the original local design preview and sample account; it is unavailable in Release. The fixed preview verification code has no role in connected authentication. UI tests explicitly select their required mode. Regenerate the project with `python3 mobile/scripts/create-project.py`; it also copies the website scorer unchanged for preview-only scoring.

## Design and icon

Matches CQI Now and JobFinder: white, cyan, pale blue, Montserrat, HermanScience header, simple navigation. Fonts include their license. The approved **Conversation to Action** head/bubble/checkmark icon is preserved in `Design/Conversation-to-Action`, including the original complete 256×256 master. `scripts/prepare-icon.swift` resizes it onto opaque white backgrounds for iOS, including 1024×1024. This is an upscale of the supplied master, not recovered source detail. No face graphic was redrawn.

## Release work

Staging must pass real email delivery and physical-device acceptance before production. App Store distribution additionally needs the enrolled Apple team, final metadata/privacy disclosures and submission review. Personal Team installs remain time limited. Account registration and basic coaching are free; optional product messages do not gate access.
