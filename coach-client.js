const $ = (id) => document.getElementById(id);
const pages = ["home", "registration", "verification", "legacy", "coach", "guide", "history", "account"];
const fields = ["task", "who", "context", "output"];
const questions = [
  ["What would you like AI to help you do?", "Describe the result you want. A clear goal is the best place to start.", "Create a 5-step plan to help my team write clearer AI prompts this week."],
  ["Who should AI act as?", "Give AI a role or perspective that fits the task.", "You are an experienced AI productivity coach helping a sales manager."],
  ["What should AI know first?", "Add the situation, audience, and any constraints that matter.", "My team of six is new to AI. We have 20 minutes for a training session and need practical examples for customer emails."],
  ["What should the answer look like?", "Choose the format, length, and details that make the answer useful.", "Return a table with an activity, a practical example, and a success measure for each step. Finish with three takeaways."],
];
let state = null, page = "home", challengeId = null, signingIn = false, dirty = false, busy = false;
let guide = { task: "", who: "", context: "", output: "", step: 0 };
let scoreRequest = null;
let notificationTimer;
const compile = () => ["who", "task", "context", "output"].filter((key) => guide[key].trim())
  .map((key) => `${key[0].toUpperCase() + key.slice(1)}: ${guide[key].trim()}`).join("\n\n");

function error(message) { $("error-message").textContent = message; if (!$("error-dialog").open) $("error-dialog").showModal(); }
function notify(message) {
  clearTimeout(notificationTimer); $("notification").textContent = message;
  notificationTimer = setTimeout(() => { $("notification").textContent = ""; }, 3000);
}
async function api(path, method = "GET", body) {
  const response = await fetch(`/api/account${path}`, { method, credentials: "same-origin",
    headers: { "Content-Type": "application/json" }, ...(body !== undefined ? { body: JSON.stringify(body) } : {}) });
  const result = await response.json();
  if (!response.ok) {
    if (response.status === 401 && state) { state = null; render(); show("home"); }
    throw new Error(result.error || "Please try again.");
  }
  return result;
}
async function action(work) {
  if (busy) return;
  busy = true; document.body.setAttribute("aria-busy", "true");
  const buttons = [...document.querySelectorAll("button")];
  const enabled = buttons.filter((button) => !button.disabled);
  enabled.forEach((button) => { button.disabled = true; });
  try { await work(); } catch (e) { error(e.message); }
  finally { busy = false; document.body.removeAttribute("aria-busy"); enabled.forEach((button) => { button.disabled = false; }); updateCount(); }
}
function show(next) {
  if (["coach", "guide", "history", "account"].includes(next) && !state) next = "registration";
  page = next; pages.forEach((id) => { $(id).hidden = id !== next; });
  document.querySelectorAll("nav [data-page]").forEach((button) => button.setAttribute("aria-current", button.dataset.page === next ? "page" : "false"));
  if (next === "guide") renderGuide();
  window.scrollTo({ top: 0 });
}
function accept(next) {
  state = next; guide = structuredClone(state.workspace.guide);
  $("draft").value = state.workspace.draftText; dirty = false; render();
}
function updateCount() {
  $("draft-count").textContent = `${$("draft").value.length}/2,000`;
  $("save-status").textContent = dirty ? "Unsaved changes" : state ? "Saved to your account" : "";
  $("score-draft").disabled = busy || $("draft").value.trim().length < 20;
}
function render() {
  $("navigation").hidden = !state;
  $("signed-in-actions").hidden = !state;
  $("signed-out-actions").hidden = Boolean(state);
  $("greeting").textContent = state ? `Welcome back, ${state.account.name}` : "Your personal prompt coach";
  $("signed-in-email").textContent = state ? `Signed in as ${state.account.email}` : "";
  if (!state) return;
  $("profile-name").textContent = state.account.name;
  $("profile-email").textContent = state.account.email;
  $("profile-verification").textContent = state.account.emailVerified ? "Email verified" : "Confirm your email using your contest email, or sign in with a verification code.";
  $("profile-contest").textContent = state.account.contestEntered ? "Your contest entry is recorded." : "You have a coaching account. Contest entry is separate.";
  $("account-updates").checked = state.account.productUpdates;
  renderScore(); renderHistory(); updateCount();
}
function renderScore() {
  const score = state.workspace.score;
  $("dimension-scores").replaceChildren();
  if (!score) { $("total-score").textContent = "Ready for your first score"; $("score-feedback").textContent = ""; return; }
  $("total-score").textContent = `${score.overallScore}/100`;
  for (const key of ["who", "task", "context", "output"]) {
    const row = document.createElement("div"); row.className = "dimension";
    const label = document.createElement("span"); label.textContent = key[0].toUpperCase() + key.slice(1);
    const progress = document.createElement("progress"); progress.max = 100; progress.value = score[`${key}Score`]; progress.setAttribute("aria-label", label.textContent);
    const value = document.createElement("strong"); value.textContent = progress.value;
    row.append(label, progress, value); $("dimension-scores").append(row);
  }
  $("score-feedback").textContent = $("draft").value === state.workspace.scoredPrompt ? score.feedbackSummary : "This draft has changed. Rescore it to update your results.";
  const strong = ["who", "task", "context", "output"].every((key) => score[`${key}Score`] >= 95);
  $("suggestion-title").textContent = strong ? "A strong foundation." : score.coachingSuggestion.title;
  $("suggestion-body").textContent = strong ? "Try your prompt with your preferred AI, then refine it based on the answer you get." : score.coachingSuggestion.body;
  $("suggestion-example").textContent = strong ? "" : score.coachingSuggestion.example;
}
function renderHistory() {
  $("history-list").replaceChildren();
  if (!state.history.length) { const p = document.createElement("p"); p.textContent = "Your first scored prompt will appear here."; $("history-list").append(p); }
  for (const item of state.history) {
    const button = document.createElement("button"); button.className = "history-card";
    const score = document.createElement("strong"); score.textContent = `${item.score.overallScore}/100`;
    const title = document.createElement("span"); title.textContent = item.text.slice(0, 200);
    const date = document.createElement("small"); date.textContent = new Date(item.createdAt).toLocaleString();
    button.append(score, title, date); button.addEventListener("click", () => {
      if (dirty && !confirm("Replace your unsaved draft with this saved version?")) return;
      $("draft").value = item.text; dirty = true; updateCount(); show("coach");
    }); $("history-list").append(button);
  }
}
function readAnswer() { if (guide.step < 4) guide[fields[guide.step]] = $("guide-answer").value; }
function renderGuide() {
  const step = guide.step;
  $("guide-progress").replaceChildren();
  fields.forEach((key, index) => { const label = document.createElement("span"); label.textContent = `${index < step ? "✓ " : ""}${key[0].toUpperCase() + key.slice(1)}`; if (index <= step) label.className = "active"; $("guide-progress").append(label); });
  $("guide-question").hidden = step === 4; $("guide-review").hidden = step !== 4;
  $("guide-previous").hidden = step === 0;
  $("guide-next").textContent = step === 4 ? "Use in Coach →" : step === 3 ? "Build my prompt →" : "Continue →";
  if (step < 4) {
    $("guide-title").textContent = questions[step][0]; $("guide-help").textContent = questions[step][1];
    $("guide-example-text").textContent = questions[step][2]; $("guide-answer").value = guide[fields[step]];
  } else $("guide-prompt").textContent = compile();
  $("guide-count").textContent = `${compile().length}/2,000 characters in your prompt`;
}
async function save(draftText = $("draft").value) {
  if (compile().length > 2000 || draftText.length > 2000) throw new Error("Keep the full prompt under 2,000 characters.");
  accept(await api("/workspace", "PATCH", { draftText, guide, expectedVersion: state.workspace.version }));
}
async function startEmail() {
  const body = { email: $("account-email").value, ...(!signingIn ? { name: $("account-name").value, productUpdates: $("product-updates").checked } : {}) };
  const response = await api("/email/start", "POST", body); challengeId = response.challengeId;
  $("verification-destination").textContent = `Enter the six-digit code sent to ${$("account-email").value}.`;
  $("verification-code").value = ""; show("verification"); $("verification-code").focus();
}

document.querySelectorAll("[data-page]").forEach((button) => button.addEventListener("click", () => show(button.dataset.page)));
function registration(signIn) { signingIn = signIn; $("name-label").hidden = signIn; $("updates-label").hidden = signIn; $("account-name").required = !signIn; $("registration-title").textContent = signIn ? "Pick up where you left off." : "Your progress. Your possibilities."; show("registration"); }
$("create-account").onclick = () => registration(false); $("sign-in").onclick = () => registration(true); $("use-code").onclick = () => show("legacy");
$("email-form").onsubmit = (event) => { event.preventDefault(); action(startEmail); };
$("resend-code").onclick = () => action(startEmail);
$("verification-form").onsubmit = (event) => { event.preventDefault(); action(async () => { accept(await api("/email/verify", "POST", { challengeId, code: $("verification-code").value })); challengeId = null; $("verification-code").value = ""; show("home"); }); };
$("legacy-form").onsubmit = (event) => { event.preventDefault(); action(async () => {
  let token = $("legacy-code").value.trim();
  if (token.startsWith("https://") || token.startsWith("http://")) token = new URL(token).pathname.split("/").pop();
  accept(await api("/legacy", "POST", { token })); $("legacy-code").value = ""; show("coach");
}); };
$("draft").oninput = () => { dirty = true; scoreRequest = null; updateCount(); renderScore(); };
$("save-draft").onclick = () => action(async () => { await save(); notify("Draft saved to your account"); });
$("score-draft").onclick = () => action(async () => {
  scoreRequest ||= crypto.randomUUID();
  accept(await api("/score", "POST", { promptText: $("draft").value, expectedVersion: state.workspace.version, requestId: scoreRequest }));
  scoreRequest = null; notify("Prompt scored and saved");
});
$("refresh").onclick = () => action(async () => { if (!dirty || confirm("Load your saved account draft and discard unsaved changes here?")) { accept(await api("/state")); notify("Your account is up to date"); } });
$("refresh-history").onclick = () => action(async () => { const next = await api("/state"); state.history = next.history; renderHistory(); });
$("new-prompt").onclick = () => { if (!dirty || confirm("Clear the unsaved draft? Scored versions stay in My prompts.")) { $("draft").value = ""; dirty = true; updateCount(); renderScore(); } };
async function copy(text, button) { try { await navigator.clipboard.writeText(text); const old = button.textContent; button.textContent = "✓ Copied"; setTimeout(() => { button.textContent = old; }, 2000); } catch { error("Copy is unavailable. Select your prompt and copy it manually."); } }
$("copy-draft").onclick = () => copy($("draft").value, $("copy-draft")); $("copy-guide").onclick = () => copy(compile(), $("copy-guide"));
$("guide-example").onclick = () => { $("guide-answer").value = questions[guide.step][2]; readAnswer(); dirty = true; };
$("guide-answer").oninput = () => { readAnswer(); dirty = true; $("guide-count").textContent = `${compile().length}/2,000 characters in your prompt`; };
$("guide-next").onclick = () => action(async () => {
  readAnswer();
  if (guide.step < 4 && !guide[fields[guide.step]].trim()) throw new Error("Add an answer before continuing.");
  if (guide.step === 4) { await save(compile()); show("coach"); notify("Your Guide Me prompt is ready to score"); }
  else { const oldStep = guide.step; guide.step++; try { await save(); } catch (e) { guide.step = oldStep; throw e; } renderGuide(); window.scrollTo({ top: 0 }); }
});
$("guide-previous").onclick = () => action(async () => { readAnswer(); const oldStep = guide.step; guide.step--; try { await save(); } catch (e) { guide.step = oldStep; throw e; } renderGuide(); });
$("guide-return").onclick = () => action(async () => { readAnswer(); await save(compile() || $("draft").value); show("coach"); });
$("guide-reset").onclick = () => action(async () => { if (confirm("Clear your Guide Me answers? Saved scored prompts stay in your history.")) { guide = { task: "", who: "", context: "", output: "", step: 0 }; await save(); renderGuide(); } });
$("account-updates").onchange = () => action(async () => { try { const next = await api("/preferences", "PATCH", { productUpdates: $("account-updates").checked }); state.account = next.account; notify("Email preference saved"); } finally { $("account-updates").checked = state.account.productUpdates; } });
$("sign-out").onclick = () => action(async () => { if (dirty && !confirm("Sign out and discard unsaved changes?")) return; await api("/logout", "POST", {}); state = null; dirty = false; $("draft").value = ""; render(); show("home"); });
$("delete-account").onclick = () => action(async () => { if (!confirm("Permanently delete your account, prompts, coaching history, and contest entry? This cannot be undone.")) return; await api("/", "DELETE"); state = null; dirty = false; $("draft").value = ""; render(); show("home"); });
window.addEventListener("beforeunload", (event) => { if (dirty) { event.preventDefault(); event.returnValue = ""; } });

try {
  const configResponse = await fetch("/api/public-config"); const config = await configResponse.json();
  $("environment").textContent = config.environment === "production" ? "Coach" : `${config.environment} · test`;
  $("update-title").textContent = config.announcement.title; $("update-body").textContent = config.announcement.body; $("update-link").href = config.announcement.url;
  if (config.accountApiVersion !== "1") throw new Error("Shared accounts are not enabled on this server yet.");
  const legacyToken = new URLSearchParams(location.hash.slice(1)).get("access");
  history.replaceState(null, "", "/coach"); // Remove the credential before any external navigation.
  if (legacyToken) { accept(await api("/legacy", "POST", { token: legacyToken })); show("coach"); }
  else {
    try { accept(await api("/state")); } catch { state = null; }
    render(); show("home");
  }
} catch (e) { show("home"); error(e.message); }
finally { $("loading").hidden = true; }
