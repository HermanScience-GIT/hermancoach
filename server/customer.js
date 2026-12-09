import crypto from "node:crypto";
import express from "express";
import { hashToken, normalizeEmail, randomToken } from "./security.js";
import { scorePrompt } from "./scoring.js";

export const emptyGuide = () => ({ task: "", who: "", context: "", output: "", step: 0 });
export const compileGuide = (guide) => ["who", "task", "context", "output"]
  .filter((key) => guide[key]?.trim())
  .map((key) => `${key[0].toUpperCase() + key.slice(1)}: ${guide[key].trim()}`).join("\n\n");
const cookieName = "hc_customer";
const sessionSeconds = 90 * 24 * 60 * 60;

function failure(status, message) { return Object.assign(new Error(message), { status }); }
const wrap = (handler) => (req, res, next) => Promise.resolve(handler(req, res)).catch(next);
const emailValid = (email) => email.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email);
const codeDigest = (secret, id, code) => crypto.createHmac("sha256", secret).update(`${id}:${code}`).digest("hex");
const cookie = (token, secure, seconds = sessionSeconds) => `${cookieName}=${token}; HttpOnly; SameSite=Lax; Path=/; Max-Age=${seconds}${secure ? "; Secure" : ""}`;

export function customerToken(req) {
  const authorization = req.headers.authorization;
  if (authorization?.startsWith("Bearer ")) return authorization.slice(7);
  return String(req.headers.cookie || "").split(";").map((s) => s.trim())
    .find((s) => s.startsWith(`${cookieName}=`))?.slice(cookieName.length + 1) || "";
}

export async function customerIdentity(db, req) {
  const token = customerToken(req);
  if (!token || token.length > 200) return null;
  const session = await db.customerSession.findUnique({ where: { tokenHash: hashToken(token) }, include: { sourceAccessToken: true } });
  if (session?.sourceAccessToken?.revokedAt) return null;
  return session && session.expiresAt > new Date() ? session : null;
}

async function lock(tx, key) {
  await tx.$executeRaw`SELECT pg_advisory_xact_lock(hashtextextended(${key}, 0))`;
}

async function limit(tx, rawKey, maximum, milliseconds) {
  const key = hashToken(rawKey);
  const current = await tx.customerRateLimit.findUnique({ where: { key } });
  const now = new Date();
  if (current && current.expiresAt > now && current.count >= maximum) throw failure(429, "Too many attempts. Please try again later.");
  await tx.customerRateLimit.upsert({ where: { key },
    create: { key, count: 1, expiresAt: new Date(+now + milliseconds) },
    update: current?.expiresAt > now ? { count: { increment: 1 } } : { count: 1, expiresAt: new Date(+now + milliseconds) },
  });
}

export async function ensureWorkspace(tx, contactId) {
  const existing = await tx.coachWorkspace.findUnique({ where: { contactId } });
  if (existing) return existing;
  const legacy = await tx.coachSession.findFirst({ where: { contactId }, orderBy: { updatedAt: "desc" } });
  return tx.coachWorkspace.upsert({ where: { contactId }, update: {}, create: {
    contactId, guide: emptyGuide(), draftText: legacy?.currentPrompt || "",
    ...(legacy ? { score: scorePrompt(legacy.currentPrompt), scoredPrompt: legacy.currentPrompt } : {}),
  } });
}

export async function accountState(db, contactId) {
  const [contact, workspace, history, submission] = await Promise.all([
    db.contact.findUniqueOrThrow({ where: { id: contactId } }),
    ensureWorkspace(db, contactId),
    db.promptRevision.findMany({ where: { contactId }, orderBy: [{ createdAt: "desc" }, { id: "desc" }], take: 100 }),
    db.promptSubmission.findUnique({ where: { contactId } }),
  ]);
  return {
    account: { id: contact.id, email: contact.email, name: contact.firstName, emailVerified: Boolean(contact.emailConfirmedAt),
      productUpdates: contact.productUpdates, contestEntered: Boolean(submission) },
    workspace: { draftText: workspace.draftText, guide: workspace.guide, version: workspace.version,
      score: workspace.score, scoredPrompt: workspace.scoredPrompt, updatedAt: workspace.updatedAt },
    history: history.map(({ id, text, score, createdAt }) => ({ id, text, score, createdAt })),
  };
}

export async function recordLegacyScore(db, contactId, promptText, score) {
  await db.$transaction(async (tx) => {
    await lock(tx, `workspace:${contactId}`);
    await ensureWorkspace(tx, contactId);
    await tx.coachWorkspace.update({ where: { contactId }, data: {
      draftText: promptText, score, scoredPrompt: promptText, version: { increment: 1 },
    } });
    await tx.promptRevision.create({ data: { contactId, text: promptText, score, requestId: crypto.randomUUID() } });
  });
}

export function createCustomerRouter({ db, sendCode, secret, publicBaseUrl, secureCookies = true }) {
  if (!secret || secret.length < 24) throw new Error("Customer accounts require a SESSION_SECRET of at least 24 characters.");
  const router = express.Router();
  router.use((req, res, next) => {
    res.set("Cache-Control", "no-store");
    const expectedOrigin = publicBaseUrl || `${req.protocol}://${req.get("host")}`;
    if (!["GET", "HEAD"].includes(req.method) && req.headers.origin && req.headers.origin !== expectedOrigin) {
      return res.status(403).json({ error: "Use Herman Coach directly to make this change." });
    }
    next();
  });

  router.post("/email/start", wrap(async (req, res) => {
    const email = normalizeEmail(req.body?.email);
    const name = req.body?.name;
    const updates = req.body?.productUpdates;
    if (!emailValid(email) || (name !== undefined && (typeof name !== "string" || name.trim().length < 1 || name.length > 100)) ||
        (updates !== undefined && typeof updates !== "boolean")) throw failure(400, "Enter a valid email and first name.");
    const id = crypto.randomUUID();
    const code = String(crypto.randomInt(100000, 1000000));
    const ip = req.socket.remoteAddress || "unknown";
    await db.$transaction(async (tx) => {
      // IP limits use the socket, never caller-controlled forwarded headers.
      await lock(tx, `email-ip:${ip}`);
      await lock(tx, `email:${email}`);
      await limit(tx, `send-ip:${ip}`, 160, 15 * 60_000);
      await limit(tx, `send-email:${email}`, 5, 15 * 60_000);
      await tx.customerChallenge.updateMany({ where: { email, consumedAt: null }, data: { consumedAt: new Date() } });
      await tx.customerChallenge.create({ data: { id, email, firstName: name?.trim(), productUpdates: updates,
        codeHash: codeDigest(secret, id, code), expiresAt: new Date(Date.now() + 10 * 60_000) } });
      await tx.customerChallenge.deleteMany({ where: { expiresAt: { lt: new Date(Date.now() - 24 * 60 * 60_000) } } });
      await tx.customerRateLimit.deleteMany({ where: { expiresAt: { lt: new Date() } } });
    });
    try {
      await sendCode({ to: email, code });
      await db.customerChallenge.update({ where: { id }, data: { deliveredAt: new Date() } });
    } catch {
      await db.customerChallenge.update({ where: { id }, data: { consumedAt: new Date() } });
      throw failure(503, "We couldn’t send your verification email. Please try again.");
    }
    res.json({ challengeId: id, expiresIn: 600, message: "Check your email for a verification code." });
  }));

  const issueSession = async (contactId, sourceAccessTokenId = null) => {
    const token = randomToken("hcs");
    await db.customerSession.create({ data: { contactId, sourceAccessTokenId, tokenHash: hashToken(token), expiresAt: new Date(Date.now() + sessionSeconds * 1000) } });
    return token;
  };

  router.post("/email/verify", wrap(async (req, res) => {
    const { challengeId, code } = req.body || {};
    if (typeof challengeId !== "string" || challengeId.length > 100 || !/^\d{6}$/.test(String(code))) throw failure(400, "Enter the six-digit code from your email.");
    const outcome = await db.$transaction(async (tx) => {
      const candidate = await tx.customerChallenge.findUnique({ where: { id: challengeId } });
      if (!candidate) return null;
      await lock(tx, `email:${candidate.email}`);
      const challenge = await tx.customerChallenge.findUnique({ where: { id: challengeId } });
      if (!challenge || challenge.consumedAt || !challenge.deliveredAt || challenge.expiresAt <= new Date() || challenge.attempts >= 5) return null;
      await tx.customerChallenge.update({ where: { id: challengeId }, data: { attempts: { increment: 1 } } });
      const expected = Buffer.from(challenge.codeHash, "hex");
      const actual = Buffer.from(codeDigest(secret, challengeId, String(code)), "hex");
      if (!crypto.timingSafeEqual(expected, actual)) return null;
      await tx.customerChallenge.update({ where: { id: challengeId }, data: { consumedAt: new Date() } });
      const existing = await tx.contact.findUnique({ where: { email: challenge.email } });
      const contact = existing ? await tx.contact.update({ where: { id: existing.id }, data: {
        emailConfirmedAt: existing.emailConfirmedAt || new Date(), emailConfirmationTokenHash: null,
      } }) : await tx.contact.create({ data: {
        email: challenge.email, firstName: challenge.firstName || "there", lastName: "",
        emailConfirmedAt: new Date(), productUpdates: challenge.productUpdates ?? false,
        ...(challenge.productUpdates ? { productUpdatesChangedAt: new Date() } : {}),
      } });
      await ensureWorkspace(tx, contact.id);
      return contact.id;
    });
    if (!outcome) throw failure(401, "That code is invalid, expired, or already used. Request a new code if needed.");
    const token = await issueSession(outcome);
    res.set("Set-Cookie", cookie(token, secureCookies));
    res.json({ ...(await accountState(db, outcome)), sessionToken: token });
  }));

  router.post("/legacy", wrap(async (req, res) => {
    const token = req.body?.token;
    if (typeof token !== "string" || token.length > 200) throw failure(400, "Enter your personal coach code.");
    const access = await db.accessToken.findUnique({ where: { tokenHash: hashToken(token) } });
    if (!access || access.revokedAt) throw failure(401, "This coach code is not valid.");
    const sessionToken = await issueSession(access.contactId, access.id);
    res.set("Set-Cookie", cookie(sessionToken, secureCookies));
    res.json({ ...(await accountState(db, access.contactId)), sessionToken });
  }));

  router.use((req, res, next) => customerIdentity(db, req).then((session) => {
    if (!session) return res.status(401).json({ error: "Sign in to your Herman Coach account." });
    req.customer = session;
    next();
  }).catch(next));

  router.get("/state", wrap(async (req, res) => res.json(await accountState(db, req.customer.contactId))));

  router.patch("/workspace", wrap(async (req, res) => {
    const { draftText, guide, expectedVersion } = req.body || {};
    if (!Number.isInteger(expectedVersion) || expectedVersion < 0 ||
        (draftText !== undefined && (typeof draftText !== "string" || draftText.length > 2000))) throw failure(400, "Check your draft and try saving again.");
    if (guide !== undefined && (!guide || typeof guide !== "object" || Array.isArray(guide) ||
        !Number.isInteger(guide.step) || guide.step < 0 || guide.step > 4 ||
        ["task", "who", "context", "output"].some((key) => typeof guide[key] !== "string" || guide[key].length > 2000) || compileGuide(guide).length > 2000)) {
      throw failure(400, "Guide Me answers must fit within the 2,000 character prompt limit.");
    }
    const contactId = req.customer.contactId;
    const updated = await db.coachWorkspace.updateMany({ where: { contactId, version: expectedVersion }, data: {
      ...(draftText !== undefined ? { draftText } : {}),
      ...(guide !== undefined ? { guide: Object.fromEntries(["task", "who", "context", "output", "step"].map((key) => [key, guide[key]])) } : {}),
      version: { increment: 1 },
    } });
    if (!updated.count) throw failure(409, "This draft changed on another device. Copy your changes, then refresh before saving.");
    res.json(await accountState(db, contactId));
  }));

  router.post("/score", wrap(async (req, res) => {
    const { promptText, expectedVersion, requestId } = req.body || {};
    if (typeof promptText !== "string" || promptText.trim().length < 20 || promptText.trim().length > 2000 ||
        !Number.isInteger(expectedVersion) || expectedVersion < 0 || typeof requestId !== "string" || !/^[\da-f-]{36}$/i.test(requestId)) throw failure(400, "Prompts must be 20–2,000 characters. Save a valid draft first.");
    const text = promptText.trim();
    const contactId = req.customer.contactId;
    await db.$transaction(async (tx) => {
      await lock(tx, `workspace:${contactId}`);
      const previous = await tx.promptRevision.findUnique({ where: { contactId_requestId: { contactId, requestId } } });
      if (previous) {
        if (previous.text !== text) throw failure(409, "This save request was already used for another prompt.");
        return;
      }
      const score = scorePrompt(text);
      const changed = await tx.coachWorkspace.updateMany({ where: { contactId, version: expectedVersion }, data: {
        draftText: text, score, scoredPrompt: text, version: { increment: 1 },
      } });
      if (!changed.count) throw failure(409, "This draft changed on another device. Copy your changes, then refresh before scoring.");
      await tx.promptRevision.create({ data: { contactId, requestId, text, score } });
    });
    res.json(await accountState(db, contactId));
  }));

  router.patch("/preferences", wrap(async (req, res) => {
    if (typeof req.body?.productUpdates !== "boolean") throw failure(400, "Choose whether to receive product updates.");
    await db.contact.update({ where: { id: req.customer.contactId }, data: {
      productUpdates: req.body.productUpdates, productUpdatesChangedAt: new Date(),
    } });
    res.json(await accountState(db, req.customer.contactId));
  }));

  router.post("/logout", wrap(async (req, res) => {
    await db.customerSession.deleteMany({ where: { id: req.customer.id } });
    res.set("Set-Cookie", cookie("", secureCookies, 0)).json({ ok: true });
  }));
  router.delete("/", wrap(async (req, res) => {
    const contact = await db.contact.findUniqueOrThrow({ where: { id: req.customer.contactId } });
    await db.$transaction(async (tx) => {
      await tx.customerChallenge.deleteMany({ where: { email: contact.email } });
      await tx.contact.delete({ where: { id: contact.id } });
    });
    res.set("Set-Cookie", cookie("", secureCookies, 0)).json({ ok: true });
  }));

  router.use((error, _req, res, _next) => {
    const status = error.status || 500;
    if (status === 429) res.set("Retry-After", "900");
    if (status === 500) console.error("Customer API failed:", error.code || error.name);
    res.status(status).json({ error: status === 500 ? "Herman Coach could not complete this request. Please try again." : error.message });
  });
  return router;
}
