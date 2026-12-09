// Local-only fixture for exercising the real app/API/database from iPhone UI
// tests and a browser. Its code-reading endpoint is never part of the app server.
import http from "node:http";
import { spawn } from "node:child_process";
import { randomBytes } from "node:crypto";

const databaseUrl = process.env.INTEGRATION_DATABASE_URL;
if (!databaseUrl || !new URL(databaseUrl).pathname.startsWith("/herman_coach_test")) throw new Error("Set INTEGRATION_DATABASE_URL to an isolated herman_coach_test database.");
const messages = new Map();
const mail = http.createServer(async (req, res) => {
  res.setHeader("Content-Type", "application/json");
  if (req.method === "GET" && req.url.startsWith("/test/otp?")) {
    const email = new URL(req.url, "http://127.0.0.1").searchParams.get("email");
    const code = messages.get(email)?.text.match(/code is: (\d{6})/)?.[1];
    res.statusCode = code ? 200 : 404;
    res.end(JSON.stringify(code ? { code } : { error: "No test message yet" })); return;
  }
  if (req.method !== "POST" || req.url !== "/emails") { res.statusCode = 404; res.end("{}"); return; }
  let body = ""; for await (const chunk of req) body += chunk;
  const payload = JSON.parse(body);
  if (!payload.to.endsWith("@example.com")) { res.statusCode = 400; res.end(JSON.stringify({ error: "Use a synthetic @example.com address" })); return; }
  messages.set(payload.to, payload);
  res.end(JSON.stringify({ id: randomBytes(12).toString("hex") }));
});
mail.listen(8880, "127.0.0.1", () => {
  const child = spawn(process.execPath, ["server/index.js"], {
    cwd: new URL("../", import.meta.url), stdio: "inherit",
    env: { ...process.env, DATABASE_URL: databaseUrl, PORT: "8879", HOST: "127.0.0.1",
      PUBLIC_BASE_URL: "http://127.0.0.1:8879", APP_ENV: "integration", NODE_ENV: "test",
      CUSTOMER_ACCOUNTS_ENABLED: "true", SESSION_SECRET: randomBytes(32).toString("hex"),
      ADMIN_EMAIL: "", ADMIN_PASSWORD_HASH: "", RESEND_API_KEY: "local-fixture-only",
      EMAIL_FROM_ADDRESS: "test@example.com", RESEND_API_BASE_URL: "http://127.0.0.1:8880" },
  });
  const stop = () => { child.kill("SIGTERM"); mail.close(); };
  process.on("SIGTERM", stop); process.on("SIGINT", stop);
  child.on("exit", () => mail.close());
  console.log("Account test server: http://127.0.0.1:8879/coach (synthetic email only)");
});
