import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import http from "node:http";
import { after, before, test } from "node:test";
import { PrismaClient } from "@prisma/client";
import { hashToken } from "../server/security.js";

const databaseUrl = process.env.INTEGRATION_DATABASE_URL;
const enabled = Boolean(databaseUrl);
if (enabled && !new URL(databaseUrl).pathname.startsWith("/herman_coach_test")) throw new Error("Integration checks require an explicitly named herman_coach_test database.");
const db = enabled ? new PrismaClient({ datasources: { db: { url: databaseUrl } } }) : null;
const prefix = `integration-${randomUUID()}`;
let server, mail, base, failMail = false;
const messages = new Map();
const emails = [];
const pause = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));

before(async () => {
  if (!enabled) return;
  mail = http.createServer(async (req, res) => {
    let data = "";
    for await (const chunk of req) data += chunk;
    const payload = JSON.parse(data);
    if (failMail) { res.writeHead(503); res.end("test provider unavailable"); return; }
    messages.set(payload.to, payload);
    res.writeHead(200, { "Content-Type": "application/json" }); res.end(JSON.stringify({ id: randomUUID() }));
  }).listen(0, "127.0.0.1");
  await once(mail, "listening");
  const probe = http.createServer().listen(0, "127.0.0.1"); await once(probe, "listening");
  const port = probe.address().port; await new Promise((resolve) => probe.close(resolve));
  base = `http://127.0.0.1:${port}`;
  server = spawn(process.execPath, ["server/index.js"], {
    cwd: new URL("../", import.meta.url),
    env: { ...process.env, DATABASE_URL: databaseUrl, PORT: String(port), HOST: "127.0.0.1",
      PUBLIC_BASE_URL: base, SESSION_SECRET: "integration-only-secret-with-more-than-24-characters",
      CUSTOMER_ACCOUNTS_ENABLED: "true", APP_ENV: "integration", NODE_ENV: "test",
      ADMIN_EMAIL: "", ADMIN_PASSWORD_HASH: "", RESEND_API_KEY: "test-provider-key",
      RESEND_API_BASE_URL: `http://127.0.0.1:${mail.address().port}`, EMAIL_FROM_ADDRESS: "test@example.com",
    }, stdio: ["ignore", "pipe", "pipe"],
  });
  let diagnostics = "";
  server.stdout.on("data", (chunk) => { diagnostics = (diagnostics + chunk).slice(-2000); });
  server.stderr.on("data", (chunk) => { diagnostics = (diagnostics + chunk).slice(-2000); });
  for (let attempt = 0; attempt < 100; attempt++) {
    if (server.exitCode !== null) throw new Error(`Test server exited: ${diagnostics}`);
    try { if ((await fetch(`${base}/health/db`)).ok) return; } catch { }
    await pause(100);
  }
  throw new Error(`Test server did not start: ${diagnostics}`);
});
after(async () => {
  if (!enabled) return;
  server?.kill("SIGTERM");
  if (server && server.exitCode === null) await once(server, "exit");
  if (mail) await new Promise((resolve) => { mail.close(resolve); mail.closeAllConnections(); });
  await db.customerChallenge.deleteMany({ where: { email: { in: emails } } });
  await db.contact.deleteMany({ where: { email: { in: emails } } });
  await db.$disconnect();
});

async function request(path, { method = "GET", body, token, cookie, origin } = {}) {
  const response = await fetch(`${base}${path}`, { method,
    headers: { "Content-Type": "application/json", ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...(cookie ? { Cookie: cookie } : {}), ...(origin ? { Origin: origin } : {}) },
    ...(body !== undefined ? { body: JSON.stringify(body) } : {}),
  });
  const payload = await response.json();
  return { response, status: response.status, payload, cookie: response.headers.get("set-cookie")?.split(";")[0] };
}
function newEmail(label) { const email = `${prefix}-${label}@example.com`; emails.push(email); return email; }
async function start(email, extra = {}) {
  const result = await request("/api/account/email/start", { method: "POST", body: { email, name: "Taylor", ...extra } });
  assert.equal(result.status, 200, JSON.stringify(result.payload));
  return { id: result.payload.challengeId, code: messages.get(email)?.text.match(/code is: (\d{6})/)?.[1] };
}
async function verify(challenge) {
  return request("/api/account/email/verify", { method: "POST", body: { challengeId: challenge.id, code: challenge.code } });
}
async function account(label) {
  const email = newEmail(label); const challenge = await start(email); const result = await verify(challenge);
  assert.equal(result.status, 200, JSON.stringify(result.payload));
  return { ...result, email, token: result.payload.sessionToken };
}
const options = { skip: !enabled };

test("real HTTP registration uses the email transport, creates identity only after proof, and never enters the contest", options, async () => {
  const email = newEmail("registration"); const challenge = await start(email);
  assert.match(challenge.code, /^\d{6}$/);
  assert.equal(await db.contact.count({ where: { email } }), 0);
  const pending = await db.customerChallenge.findUnique({ where: { id: challenge.id } });
  assert.notEqual(pending.codeHash, challenge.code);
  const result = await verify(challenge);
  assert.equal(result.status, 200);
  assert.equal(result.payload.account.emailVerified, true);
  assert.equal(result.payload.account.productUpdates, false);
  assert.equal(result.payload.account.contestEntered, false);
  assert.equal(await db.promptSubmission.count({ where: { contactId: result.payload.account.id } }), 0);
  assert.match(result.response.headers.get("set-cookie"), /HttpOnly; SameSite=Lax/);
  assert.equal(result.response.headers.get("cache-control"), "no-store");
  assert.equal((await verify(challenge)).status, 401);
});

test("iPhone bearer session and website cookie share Guide Me, drafts, scores, history, and preferences", options, async () => {
  const user = await account("shared");
  const website = await verify(await start(user.email));
  assert.equal(website.payload.account.id, user.payload.account.id);
  const guide = { task: "Create a 5-step training plan for my team.", who: "You are an experienced AI productivity coach.", context: "We have six new sales representatives and 20 minutes for training.", output: "Return a table with activity, example, and success measure.", step: 4 };
  const prompt = `Who: ${guide.who}\n\nTask: ${guide.task}\n\nContext: ${guide.context}\n\nOutput: ${guide.output}`;
  const saved = await request("/api/account/workspace", { method: "PATCH", token: user.token, body: { expectedVersion: 0, draftText: prompt, guide } });
  assert.equal(saved.status, 200);
  const web = await request("/api/account/state", { cookie: website.cookie });
  assert.equal(web.payload.workspace.draftText, prompt);
  assert.deepEqual(web.payload.workspace.guide, guide);
  const requestId = randomUUID();
  const scoringBody = { promptText: prompt, expectedVersion: 1, requestId };
  const scored = await request("/api/account/score", { method: "POST", cookie: website.cookie, origin: base, body: scoringBody });
  assert.equal(scored.status, 200);
  assert.equal(scored.payload.history.length, 1);
  const native = await request("/api/account/state", { token: user.token });
  assert.equal(native.payload.history[0].text, prompt);
  assert.deepEqual(native.payload.workspace.score, scored.payload.workspace.score);
  const retry = await request("/api/account/score", { method: "POST", token: user.token, body: scoringBody });
  assert.equal(retry.status, 200); assert.equal(retry.payload.history.length, 1);
  const reused = await request("/api/account/score", { method: "POST", token: user.token, body: { ...scoringBody, promptText: prompt + "Different." } });
  assert.equal(reused.status, 409);
  const preference = await request("/api/account/preferences", { method: "PATCH", token: user.token, body: { productUpdates: true } });
  assert.equal(preference.status, 200);
  assert.equal((await request("/api/account/state", { cookie: website.cookie })).payload.account.productUpdates, true);
});

test("concurrent edits never silently overwrite one another and stale scoring cannot create a revision", options, async () => {
  const user = await account("concurrency");
  const edits = await Promise.all(["Draft from website", "Draft from iPhone"].map((draftText) => request("/api/account/workspace", { method: "PATCH", token: user.token, body: { expectedVersion: 0, draftText } })));
  assert.deepEqual(edits.map((result) => result.status).sort(), [200, 409]);
  const stale = await request("/api/account/score", { method: "POST", token: user.token, body: { expectedVersion: 0, promptText: "Create a detailed training plan for my team.", requestId: randomUUID() } });
  assert.equal(stale.status, 409);
  assert.equal((await request("/api/account/state", { token: user.token })).payload.history.length, 0);
});

test("wrong, expired, superseded and replayed codes fail; concurrent redemption has one winner", options, async () => {
  const email = newEmail("codes");
  let challenge = await start(email);
  for (let i = 0; i < 5; i++) assert.equal((await verify({ ...challenge, code: "000000" })).status, 401);
  assert.equal((await verify(challenge)).status, 401);
  challenge = await start(email);
  await db.customerChallenge.update({ where: { id: challenge.id }, data: { expiresAt: new Date(0) } });
  assert.equal((await verify(challenge)).status, 401);
  const older = await start(email); const newer = await start(email);
  assert.equal((await verify(older)).status, 401);
  const parallel = await Promise.all([verify(newer), verify(newer)]);
  assert.deepEqual(parallel.map((result) => result.status).sort(), [200, 401]);
});

test("provider failure fails closed and resend abuse is limited", options, async () => {
  const email = newEmail("mail-failure");
  failMail = true;
  try {
    const result = await request("/api/account/email/start", { method: "POST", body: { email } });
    assert.equal(result.status, 503);
    assert.equal(result.payload.challengeId, undefined);
    assert.equal(await db.contact.count({ where: { email } }), 0);
  } finally { failMail = false; }
  for (let i = 0; i < 4; i++) await start(email);
  const blocked = await request("/api/account/email/start", { method: "POST", body: { email } });
  assert.equal(blocked.status, 429);
});

test("account isolation, cross-origin rejection, logout and deletion revoke access", options, async () => {
  const a = await account("owner-a"); const b = await account("owner-b");
  const changed = await request("/api/account/workspace", { method: "PATCH", token: b.token, body: { contactId: a.payload.account.id, expectedVersion: 0, draftText: "Only B should see this draft" } });
  assert.equal(changed.status, 200);
  assert.equal((await request("/api/account/state", { token: a.token })).payload.workspace.draftText, "");
  assert.equal((await request("/api/account/preferences", { method: "PATCH", cookie: a.cookie, origin: "https://unrelated.example", body: { productUpdates: true } })).status, 403);
  assert.equal((await request("/api/account/state", { token: "invalid" })).status, 401);
  assert.equal((await request("/api/account/logout", { method: "POST", token: b.token, body: {} })).status, 200);
  assert.equal((await request("/api/account/state", { token: b.token })).status, 401);
  assert.equal((await request("/api/account/", { method: "DELETE", token: a.token })).status, 200);
  assert.equal((await request("/api/account/state", { token: a.token })).status, 401);
  assert.equal(await db.contact.count({ where: { id: a.payload.account.id } }), 0);
});

test("an app-first registrant can enter the contest once without replacing coaching work", options, async () => {
  const user = await account("app-first");
  const draft = "Keep this private practice prompt and its coaching history.";
  await request("/api/account/score", { method: "POST", token: user.token, body: { expectedVersion: 0, promptText: draft, requestId: randomUUID() } });
  const entry = { email: user.email, firstName: "Taylor", lastName: "Tester", promptText: "Create a concise research plan for a new product launch.", contestAgreement: true };
  const anonymous = await request("/api/entries", { method: "POST", body: entry });
  assert.equal(anonymous.payload.signInUrl, "/coach");
  assert.equal(await db.promptSubmission.count({ where: { contactId: user.payload.account.id } }), 0);
  const submitted = await request("/api/entries", { method: "POST", token: user.token, body: entry });
  assert.equal(submitted.status, 200); assert.equal(submitted.payload.alreadyEntered, false);
  const repeated = await request("/api/entries", { method: "POST", token: user.token, body: { ...entry, promptText: "This different submission must not replace the original contest entry." } });
  assert.equal(repeated.payload.alreadyEntered, true);
  const original = await db.promptSubmission.findUnique({ where: { contactId: user.payload.account.id } });
  assert.equal(original.promptText, entry.promptText);
  const state = await request("/api/account/state", { token: user.token });
  assert.equal(state.payload.workspace.draftText, draft); assert.equal(state.payload.history.length, 1);
});

test("website-first contest entrants reuse the same identity; emailed coach credentials are not exposed by repeat entry", options, async () => {
  const email = newEmail("web-first");
  const entry = { email, firstName: "Taylor", lastName: "Tester", promptText: "Write a practical plan to improve our customer onboarding process.", contestAgreement: true };
  const first = await request("/api/entries", { method: "POST", body: entry });
  assert.equal(first.status, 200); assert.ok(first.payload.coachUrl);
  const rawToken = new URL(first.payload.coachUrl).pathname.split("/").pop();
  const legacy = await request("/api/account/legacy", { method: "POST", body: { token: rawToken } });
  assert.equal(legacy.status, 200); assert.equal(legacy.payload.account.emailVerified, false);
  const native = await verify(await start(email));
  assert.equal(native.payload.account.id, legacy.payload.account.id);
  assert.equal(native.payload.account.emailVerified, true);
  assert.equal(native.payload.workspace.draftText, entry.promptText);
  const repeated = await request("/api/entries", { method: "POST", body: entry });
  assert.equal(repeated.payload.coachUrl, null); assert.equal(repeated.payload.emailCoachUrl, undefined);
  assert.equal(await db.contact.count({ where: { email } }), 1);
  await db.accessToken.updateMany({ where: { tokenHash: hashToken(rawToken) }, data: { revokedAt: new Date() } });
  assert.equal((await request("/api/account/legacy", { method: "POST", body: { token: rawToken } })).status, 401);
  assert.equal((await request("/api/account/state", { token: legacy.payload.sessionToken })).status, 401);
  assert.equal((await request("/api/account/state", { token: native.payload.sessionToken })).status, 200);
});
