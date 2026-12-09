# Prototype verification

## Baseline

- Isolated checkout: `.worktrees/iphone-coach-guide-me`, branch `codex/iphone-coach-guide-me`.
- Base: `1a009484dab9670eb5a0eaf71123122685eac5e9`, fetched from `origin/main` after verifying that Railway production follows `HermanScience-GIT/hermancoach` branch `main`.
- Existing Node suite: 14/14 passed with local networking allowed. The initial sandbox run could not bind temporary HTTP servers; no source changes were made to address that environment restriction.
- Xcode simulator build and UI-test build passed.
- Project and Info.plist pass `plutil -lint`.
- Bundled `HermanCoach/scoring.js` matches `../server/scoring.js` byte for byte. The complete Guide Me example returns 100 overall and in each dimension in the existing web scorer.

## UI-check diagnostics

1. Observed: first UI run reached Guide Me review, but an assertion looking for an accessibility layout container failed. Hypothesis: SwiftUI does not expose that stack as an `otherElements` container. Changed variable: test locator only, from container identity to visible review title. Expected: identify the actual review screen without changing app behavior. Result: title assertion passed in the next run; screenshot confirms the completed prompt and copy control.
2. Observed: the copy control is visible in the review screenshot, but the test does not find its nested accessibility identifier. Hypothesis: the parent stack identifier masks the child's identifier. Changed variable: copy test locator only, from identifier to visible button label. Expected: activate the visible Copy button and verify its Copied feedback. Also wait for the actual registration/verification controls before capturing those screens.

The partial Guide Me test passed in both initial runs: returning carries its partial prompt into Coach and navigating between steps retains earlier answers.

## Final results

- Full registration-to-returning-welcome flow: **passed**, 57.356 seconds, zero failures (`previews/final-flow.xcresult`). This includes invalid-code rejection, successful verification, all four Guide Me answers, Copy/Copied feedback, the exact compiled prompt in Coach, native scoring of 100 matching the web scorer, saved history, and persistence after terminating and reopening the app.
- Partial Guide Me / previous-step flow: **passed**, 19.689 seconds, zero failures in the preceding run. No application source changed between those two runs; only test selectors and screenshot readiness checks changed.
- Both earlier failures were test locator assumptions. The final checks target the visible review title and Copy label; no application change was needed to pass them.
- Screenshots for eleven states are attached to the final result and exported under `previews/final-export`.
- Xcode is open on the isolated project with the dedicated **Herman Coach Preview** run destination selected.

## Final visual refinement

Observed in the score screenshot: the shared scorer supplies a generic weakest-dimension suggestion even when all four dimensions are 100. Hypothesis: the native screen unconditionally displaying that suggestion makes an already complete prompt look incomplete. Single variable changed: the native feedback presentation when every dimension is at least 95; the scorer and numeric results remain untouched. Expected: show a useful next action instead of asking the user to add a role already present. After this presentation-only change, Xcode rebuilt and successfully launched the app; Xcode reports `Running HermanCoach on Herman Coach Preview`, and the signed-in welcome screen was visually confirmed. The automated flow results above precede this final text/presentation adjustment.

## Scope

No backend, production database, email provider, deployment, other checkout, or other simulator was changed. The native app is a local interactive preview. The app icon is pending the separately supplied asset.

## Physical iPhone delivery — December 9, 2026

- Signed device build succeeded with the existing Personal Team, using command-line signing overrides; project source and signing defaults were not changed.
- Initial install failed because the phone was locked. After the user unlocked it, installation reached the explicit three-app limit for free development profiles.
- The user explicitly selected removal of the older `com.hermanscience.cqinow` app, preserving CQI Now Staging and JobFinder.
- Before removal, the older app's data container was copied successfully (80 files, 32,527,671 bytes). A durable ZIP was written and verified in `/Users/michaelanderson/Downloads/HermanCoach-Backup-20261209-5ur2hxfa/CQI-Now-app-data.zip`. This is an app-data backup, not an exported Keychain or a complete device backup.
- Removed only the selected older CQI Now app, then successfully installed `com.hermanscience.coach.prototype`, version 0.1.0, build 1. An independent installed-app query confirmed the exact version.
- Independent queries confirmed CQI Now Staging 0.1.0 build 9 and JobFinder 0.1.0 build 1 remain installed.
- Automatic launch was denied because the phone had locked again. The user was told to unlock and tap Herman Coach. Physical launch and end-user acceptance are not claimed.
- The issued provisioning profile expires December 16, 2026 at 15:23:06 UTC (10:23:06 a.m. Eastern). Refreshing the development build or moving to enrolled-team distribution is needed afterward.
- Confirmed the backend already has a reusable Resend email transport and an administrator code-delivery pattern. Customer registration will need its own verification routes and template, sharing the transport rather than administrator access.
- Integration planning found that `/api/entries` currently treats any existing Contact as an existing contest entrant. This must be separated when introducing app-first accounts, so a coaching registrant can later create their first contest submission.

## Connected integration — December 9, 2026

The earlier prototype-only scope above is historical. This branch now contains the authenticated backend, shared web client and native integration. Production remains unchanged.

- All 22 Node checks passed against a dedicated PostgreSQL 18 database, including eight real HTTP integration scenarios. The controlled Resend-shaped fixture verifies transport behavior without sending email. Cases cover signup proof, existing contest identities, app-first contest submission, shared drafts/Guide/history/preferences, conflict detection, scoring idempotency, code expiry/replay/attempt limits, provider failure, account isolation, CSRF, logout and deletion.
- Dependency audit identified the published Effect JSON serializer advisory in the Prisma tooling dependency. A scoped override updates Effect to 3.22.1; `npm audit` reports zero vulnerabilities.
- Observed native failure: verification succeeded on the server, but the app reported it could not securely save sign-in. Hypothesis: simulator build had signing disabled, preventing Keychain access. Single variable changed: reran with CODE_SIGNING_ALLOWED=YES; no app source change. Expected: save the session and dismiss registration. Result: the full connected native flow passed in 53.379 seconds, including registration, all Guide Me steps, server scoring, independent website sign-in/edit, native refresh, relaunch and shared history. `previews/connected-signed.xcresult` contains screenshots.
- Code review found legacy-exchanged sessions outliving revocation of the original access token. Added a source-token relation with cascade deletion and revocation checks; a regression assertion distinguishes revoked legacy sessions from independently email-verified sessions.
- Icon rendering: AppKit rendering trapped before output. Replaced only the renderer with CoreGraphics/ImageIO; generated all asset sizes successfully, confirmed 1024×1024 opaque output and byte-identical original 256-pixel master.
- Isolated Railway test project: herman-coach-iphone-staging, environment staging, separate PostgreSQL volume. It reuses only the existing Resend configuration and has a new session secret; no production records or admin credentials were copied.

Cloud email delivery and physical-device results are recorded separately after their checks complete.

## Staging deployment and device installation

- Branch commit 6169e36 deployed successfully to `https://hermancoach-staging-staging.up.railway.app/coach`. All five migrations applied to the new staging PostgreSQL database. `/health/db` returned HTTP 200 with database reachable.
- A live registration request sent a real Resend message to the owner’s email. Outlook independently confirmed delivery of “Your Herman Coach verification code” on December 9 at 15:59:33 UTC. The connector withholds OTP values, so interactive verification awaits the owner’s code.
- Device build baseline failed because a certificate SHA was supplied together with automatic signing. Single variable changed: CODE_SIGN_IDENTITY=Apple Development. Expected: Xcode resolves the existing team certificate. Result: Staging device build passed.
- Installed and independently queried Herman Coach Test 0.2.0 build 2 on Nessus. CQI Now Staging 0.1.0 build 9 and JobFinder 0.1.0 build 1 remain installed. Launch was denied specifically because the phone was locked; physical acceptance remains pending.
- The installed build uses only the staging HTTPS origin and includes the approved app icon. The original preview data is separate from connected sessions; no prototype sign-in is treated as a verified account.

## Final automated acceptance

- Full native suite after staging configuration: **3 tests passed, zero failures**, 127.274 seconds (`previews/all-integrated-flows.xcresult`); connected registration/synchronization and both preview regression scenarios passed together.
- Final Node suite after legacy-session revocation protection: **22 passed, zero failures, zero skipped**.
- Browser UI acceptance against the real local backend: verified signup, all four guided steps, compiled prompt handoff, visible Copied feedback, 100/100 server score, saved history, and remembered signed-in welcome after reload. Closed that temporary test tab afterward.
- Signed-device bundle verification passed with codesign; packaged Info.plist confirms staging origin/environment, version 0.2.0 build 2 and AppIcon. Profile expires December 16, 2026 at 15:23:06 UTC (10:23:06 a.m. Eastern).
- Staging public configuration reports the configured live announcement, account API version 1 and staging environment. Production still serves its previous public configuration, has a healthy database, and retains its November 14 deployment with no pending changes.
- Draft review: https://github.com/HermanScience-GIT/hermancoach/pull/3. Live OTP verification and unlocked-device acceptance remain pending, as explicitly noted in the review.
