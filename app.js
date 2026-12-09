const screens = Array.from(document.querySelectorAll("[data-screen]"));
const promptForm = document.querySelector("#prompt-form");
const contactForm = document.querySelector("#contact-form");
const promptInput = document.querySelector("#prompt-input");
const charCount = document.querySelector("#char-count");
const backResultsButton = document.querySelector("#back-results");
const copyPromptButton = document.querySelector("#copy-prompt");
const rescoreDraftButton = document.querySelector("#rescore-draft");
const draftInput = document.querySelector("#draft-input");
const draftCharCount = document.querySelector("#draft-char-count");
const toast = document.querySelector("#toast");
const scoringScreen = document.querySelector('[data-screen="scoring"]');
const scoringTitle = document.querySelector("#scoring-title");
const scoringStatus = document.querySelector("#scoring-status");
const scoringRows = Array.from(document.querySelectorAll("[data-scoring-dimension]"));
const scoreScreen = document.querySelector('[data-screen="score"]');
const coachScreen = document.querySelector('[data-screen="coach"]');
const scoreHero = document.querySelector(".score-hero");
const scoreDimensionPanel = document.querySelector(".score-right .dimension-panel");
const coachScorePanel = document.querySelector(".coach-score-panel");
const firstNameInput = document.querySelector("#first-name-input");
const lastNameInput = document.querySelector("#last-name-input");
const emailInput = document.querySelector("#email-input");
const coachSuggestionTitle = document.querySelector("#coach-suggestion-title");
const coachSuggestionBody = document.querySelector("#coach-suggestion-body");
const coachSuggestionOutput = document.querySelector("#coach-suggestion-output");
const coachTotalScore = document.querySelector("#coach-total-score");
const weeklyLeaderMessage = document.querySelector("#weekly-leader-message");
const duplicateEntryNotice = document.querySelector("#duplicate-entry-notice");
const duplicateCoachLink = document.querySelector("#duplicate-coach-link");
const cqiLink = document.querySelector("#cqi-link");
const entrySuccessModal = document.querySelector("#entry-success-modal");
const entrySuccessEmail = document.querySelector("#entry-success-email");
const confirmEntrySuccessButton = document.querySelector("#confirm-entry-success");
const openContextVideoButton = document.querySelector("#open-context-video");
const closeContextVideoButton = document.querySelector("#close-context-video");
const contextVideoModal = document.querySelector("#context-video-modal");
const contextVideo = document.querySelector("#context-video");

const demoToken = "hsc-7f4a9d2b81";
const demoCoachStateKey = `hermanCoachDemo:${demoToken}`;
const coachDraftMaxLength = 2000;
let currentPromptText = promptInput.value.trim();
let currentScore = null;
let previousFocusElement = null;
let pendingCoachUrl = null;

function showScreen(name, options = {}) {
  if (name === "coach") {
    closeContextVideo({ restoreFocus: false });
  }

  screens.forEach((screen) => {
    screen.classList.toggle("hidden", screen.dataset.screen !== name);
  });

  if (name === "coach" && !options.skipHistory) {
    const coachUrl = options.coachUrl || `/u/${demoToken}`;
    history.pushState({ screen: "coach" }, "", coachUrl);
  } else if (name === "score" && !options.skipHistory) {
    history.pushState({ screen: "score" }, "", `/#score`);
  }

  if (!options.skipScroll) {
    window.scrollTo({ top: 0, behavior: "smooth" });
  }
}

function updateCount() {
  charCount.textContent = String(promptInput.value.length);
}

function updateDraftCount() {
  if (draftCharCount) {
    draftCharCount.textContent = String(draftInput.value.length);
  }
}

function showToast(message) {
  toast.textContent = message;
  toast.classList.add("visible");
  window.setTimeout(() => toast.classList.remove("visible"), 1800);
}

function openContextVideo() {
  if (!contextVideoModal) return;
  previousFocusElement = document.activeElement;
  contextVideoModal.classList.remove("hidden");
  document.body.classList.add("modal-open");
  closeContextVideoButton?.focus();
  if (contextVideo) {
    contextVideo.currentTime = 0;
    contextVideo.play().catch(() => {
      showToast("Press play to start the video");
    });
  }
}

function closeContextVideo({ restoreFocus = true } = {}) {
  if (!contextVideoModal) return;
  contextVideoModal.classList.add("hidden");
  document.body.classList.remove("modal-open");
  if (contextVideo) {
    contextVideo.pause();
  }
  if (restoreFocus && previousFocusElement) {
    previousFocusElement.focus();
  }
}

function openEntrySuccessModal({ email, coachUrl }) {
  if (!coachUrl) return;
  if (!entrySuccessModal || !entrySuccessEmail || !confirmEntrySuccessButton) {
    window.location.assign(coachUrl);
    return;
  }

  pendingCoachUrl = coachUrl;
  entrySuccessEmail.textContent = email || emailInput.value.trim();
  entrySuccessModal.classList.remove("hidden");
  document.body.classList.add("modal-open");
  confirmEntrySuccessButton.focus();
}

function confirmEntrySuccess() {
  if (!pendingCoachUrl) return;
  confirmEntrySuccessButton.disabled = true;
  window.location.assign(pendingCoachUrl);
}

async function apiFetch(path, options = {}) {
  const response = await fetch(path, {
    headers: {
      "Content-Type": "application/json",
      ...(options.headers || {}),
    },
    ...options,
  });
  const payload = await response.json().catch(() => ({}));
  if (!response.ok) {
    throw new Error(payload.error || "Something went wrong");
  }
  return payload;
}

function setButtonLoading(button, label) {
  const original = button.textContent;
  button.textContent = label;
  button.disabled = true;
  return () => {
    button.textContent = original;
    button.disabled = false;
  };
}

function wait(milliseconds) {
  return new Promise((resolve) => window.setTimeout(resolve, milliseconds));
}

function resetScoringProgress() {
  if (scoringTitle) scoringTitle.textContent = "Scoring your prompt…";
  if (scoringStatus) scoringStatus.textContent = "Reviewing role, task, context, and output.";
  if (scoringScreen) scoringScreen.setAttribute("aria-busy", "true");

  scoringRows.forEach((row) => {
    row.classList.remove("is-active", "is-complete");
    const bar = row.querySelector(".bar i");
    const value = row.querySelector("strong");
    if (bar) {
      bar.style.width = "0%";
      bar.style.setProperty("--score-width", "100");
    }
    if (value) value.textContent = "0";
  });
}

function animateScoringValue(element, target, duration) {
  if (!element || duration === 0) {
    if (element) element.textContent = String(target);
    return Promise.resolve();
  }

  return new Promise((resolve) => {
    const startedAt = performance.now();
    function update(now) {
      const progress = Math.min((now - startedAt) / duration, 1);
      const easedProgress = 1 - Math.pow(1 - progress, 3);
      element.textContent = String(Math.round(target * easedProgress));
      if (progress < 1) {
        window.requestAnimationFrame(update);
      } else {
        resolve();
      }
    }
    window.requestAnimationFrame(update);
  });
}

async function showScoringProgress(score) {
  const prefersReducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  const animationDuration = prefersReducedMotion ? 0 : 480;
  const stepPause = prefersReducedMotion ? 0 : 120;
  const completionPause = prefersReducedMotion ? 250 : 700;
  const dimensionLabels = {
    whoScore: "Who",
    taskScore: "Task",
    contextScore: "Context",
    outputScore: "Output",
  };

  for (const row of scoringRows) {
    const scoreKey = row.dataset.scoringDimension;
    const scoreValue = Number(score[scoreKey]) || 0;
    const bar = row.querySelector(".bar i");
    const value = row.querySelector("strong");

    if (scoringStatus) scoringStatus.textContent = `Scoring ${dimensionLabels[scoreKey]}…`;
    row.classList.add("is-active");
    if (bar) {
      bar.style.setProperty("--score-width", String(Math.max(scoreValue, 1)));
      window.requestAnimationFrame(() => {
        bar.style.width = `${scoreValue}%`;
      });
    }
    await animateScoringValue(value, scoreValue, animationDuration);
    row.classList.remove("is-active");
    row.classList.add("is-complete");
    await wait(stepPause);
  }

  if (scoringTitle) scoringTitle.textContent = "Scoring complete";
  if (scoringStatus) scoringStatus.textContent = "Your detailed results are ready.";
  if (scoringScreen) scoringScreen.setAttribute("aria-busy", "false");
  await wait(completionPause);
}

function applyScore(score) {
  currentScore = score;
  document.querySelector("#overall-score").textContent = String(score.overallScore);
  if (coachTotalScore) {
    coachTotalScore.textContent = String(score.overallScore);
  }
  if (scoreHero) {
    const heading = scoreHero.querySelector("h2");
    const body = scoreHero.querySelector("p:last-child");
    if (heading) heading.textContent = score.headline;
    if (body) body.textContent = score.feedbackSummary;
  }
  updateScorePanel(scoreDimensionPanel, score);
  updateScorePanel(coachScorePanel, score);
  applySuggestion(score.coachingSuggestion);
}

function applySuggestion(suggestion) {
  if (!suggestion) return;
  if (coachSuggestionTitle) {
    coachSuggestionTitle.textContent = suggestion.title;
  }
  if (coachSuggestionBody) {
    coachSuggestionBody.textContent = suggestion.body;
  }
  if (coachSuggestionOutput) {
    coachSuggestionOutput.textContent = suggestion.example;
  }
}

function showDuplicateEntryNotice(payload) {
  if (!duplicateEntryNotice || !duplicateCoachLink || !payload.coachUrl) {
    showToast(payload.message || "You already entered. We resent your coach link.");
    return;
  }

  duplicateCoachLink.href = payload.coachUrl;
  duplicateEntryNotice.classList.remove("hidden");
  duplicateEntryNotice.scrollIntoView({ behavior: "smooth", block: "nearest" });
  showToast("You already entered. Your coach link is ready.");
}

function updateScorePanel(panel, score) {
  if (!panel) return;
  const rows = panel.querySelectorAll(".dimension-row");
  const values = [score.whoScore, score.taskScore, score.contextScore, score.outputScore];
  rows.forEach((row, index) => {
    const value = values[index];
    const bar = row.querySelector(".bar i");
    const label = row.querySelector("strong");
    if (bar) {
      bar.style.width = `${value}%`;
      bar.style.setProperty("--score-width", String(value));
    }
    if (label) label.textContent = String(value);
  });
}

async function loadWeeklyLeader() {
  if (!weeklyLeaderMessage) return;
  try {
    const payload = await apiFetch("/api/leaderboard/weekly");
    if (payload.message) {
      weeklyLeaderMessage.textContent = payload.message;
    }
  } catch {
    weeklyLeaderMessage.textContent = "Jordan has the best score of 35/100 this week";
  }
}

async function loadPublicConfig() {
  if (!cqiLink) return;
  try {
    const payload = await apiFetch("/api/public-config");
    if (payload.cqiLink) {
      cqiLink.href = payload.cqiLink;
    }
    if (payload.accountApiVersion === "1") {
      document.querySelector("#account-sign-in")?.classList.remove("hidden");
      const token = tokenFromPath();
      if (token && token !== demoToken) {
        window.location.replace(`/coach#access=${encodeURIComponent(token)}`);
      }
    }
  } catch {
    cqiLink.href = "https://hermancqinow.com/?utm_source=landing_page&utm_medium=web&utm_campaign=herman_coach_tool";
  }
}

function tokenFromPath() {
  if (!window.location.pathname.startsWith("/u/")) {
    return "";
  }
  return decodeURIComponent(window.location.pathname.slice(3));
}

async function loadCoachSession() {
  const token = tokenFromPath();
  if (!token) {
    return;
  }
  if (token === demoToken) {
    loadDemoCoachState();
    return;
  }
  try {
    const payload = await apiFetch(`/api/coach/session?token=${encodeURIComponent(token)}`);
    if (payload.coachSession?.currentPrompt) {
      draftInput.value = payload.coachSession.currentPrompt;
      updateDraftCount();
    }
    if (payload.score) {
      applyScore(payload.score);
    }
    if (payload.sharingNotice) {
      showToast("This personal coach link may be shared. Get your own link from the challenge page.");
    }
  } catch (error) {
    showToast(error.message);
  }
}

function loadDemoCoachState() {
  try {
    const savedState = JSON.parse(window.sessionStorage.getItem(demoCoachStateKey) || "null");
    if (savedState?.currentPrompt) {
      draftInput.value = savedState.currentPrompt;
      updateDraftCount();
    }
    if (savedState?.score) {
      applyScore(savedState.score);
    }
  } catch {
    try {
      window.sessionStorage.removeItem(demoCoachStateKey);
    } catch {
      // Browser storage can be disabled; the demo still works without refresh persistence.
    }
  }
}

function saveDemoCoachState(currentPrompt, score) {
  try {
    window.sessionStorage.setItem(demoCoachStateKey, JSON.stringify({ currentPrompt, score }));
  } catch {
    // The demo still works when browser storage is unavailable; it simply resets on refresh.
  }
}

promptInput.addEventListener("input", updateCount);
draftInput.addEventListener("input", updateDraftCount);
updateCount();
updateDraftCount();
loadWeeklyLeader();
loadPublicConfig();

if (openContextVideoButton) {
  openContextVideoButton.addEventListener("click", openContextVideo);
}

if (closeContextVideoButton) {
  closeContextVideoButton.addEventListener("click", closeContextVideo);
}

if (confirmEntrySuccessButton) {
  confirmEntrySuccessButton.addEventListener("click", confirmEntrySuccess);
}

document.querySelectorAll("[data-close-context-video]").forEach((element) => {
  element.addEventListener("click", closeContextVideo);
});

document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && contextVideoModal && !contextVideoModal.classList.contains("hidden")) {
    closeContextVideo();
  }
});

promptForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  const prompt = promptInput.value.trim();
  if (prompt.length < 20) {
    showToast("Add a little more prompt detail first");
    promptInput.focus();
    return;
  }
  const finishLoading = setButtonLoading(promptForm.querySelector("button"), "Scoring...");
  resetScoringProgress();
  showScreen("scoring");
  try {
    const payload = await apiFetch("/api/score-preview", {
      method: "POST",
      body: JSON.stringify({ promptText: prompt }),
    });
    currentPromptText = prompt;
    applyScore(payload.score);
    await showScoringProgress(payload.score);
    showScreen("score");
  } catch (error) {
    showScreen("challenge");
    showToast(error.message);
  } finally {
    finishLoading();
  }
});

contactForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  if (!currentPromptText) {
    showToast("Score a prompt first");
    showScreen("challenge");
    return;
  }
  const finishLoading = setButtonLoading(contactForm.querySelector("button"), "Submitting...");
  try {
    const payload = await apiFetch("/api/entries", {
      method: "POST",
      body: JSON.stringify({
        firstName: firstNameInput.value,
        lastName: lastNameInput.value,
        email: emailInput.value,
        promptText: currentPromptText,
        score: currentScore,
        contestAgreement: contactForm.querySelector('input[type="checkbox"]').checked,
      }),
    });
    if (!payload.coachUrl) {
      showToast(payload.message || "We will resend your existing coach link.");
      return;
    }
    if (payload.alreadyEntered) {
      showDuplicateEntryNotice(payload);
      return;
    }
    openEntrySuccessModal(payload);
  } catch (error) {
    showToast(error.message);
  } finally {
    finishLoading();
  }
});

if (backResultsButton) {
  backResultsButton.addEventListener("click", () => {
    showScreen("score");
  });
}

copyPromptButton.addEventListener("click", async () => {
  try {
    await navigator.clipboard.writeText(draftInput.value);
    showToast("Copied prompt to clipboard");
  } catch {
    showToast("Copy unavailable in this browser");
  }
});

rescoreDraftButton.addEventListener("click", async () => {
  const token = tokenFromPath();
  const currentPrompt = draftInput.value.trim();
  if (!token) {
    showToast("Open your personal coach link before rescoring");
    return;
  }
  if (currentPrompt.length < 20) {
    showToast("Add a little more prompt detail first");
    draftInput.focus();
    return;
  }
  if (currentPrompt.length > coachDraftMaxLength) {
    showToast("Keep coach drafts under 2,000 characters");
    draftInput.focus();
    return;
  }
  const finishLoading = setButtonLoading(rescoreDraftButton, "Rescoring...");
  try {
    const payload = await apiFetch("/api/coach/rescore", {
      method: "POST",
      body: JSON.stringify({
        token,
        currentPrompt,
      }),
    });
    if (payload.coachSession?.currentPrompt) {
      draftInput.value = payload.coachSession.currentPrompt;
      updateDraftCount();
    }
    if (payload.score) {
      applyScore(payload.score);
      if (token === demoToken) {
        saveDemoCoachState(currentPrompt, payload.score);
      }
    }
    showToast("Draft rescored");
  } catch (error) {
    showToast(error.message);
  } finally {
    finishLoading();
  }
});

document.querySelectorAll("[data-jump]").forEach((button) => {
  button.addEventListener("click", () => {
    const target = button.dataset.jump;
    if (target === "challenge") {
      history.pushState({ screen: "challenge" }, "", "./");
      showScreen("challenge");
      return;
    }
    showScreen("coach");
  });
});

window.addEventListener("popstate", () => {
  if (window.location.pathname.startsWith("/u/")) {
    showScreen("coach", { skipScroll: true, skipHistory: true });
    loadCoachSession();
  } else if (window.location.hash === "#score") {
    showScreen("score", { skipScroll: true, skipHistory: true });
  } else {
    showScreen("challenge", { skipScroll: true });
  }
});

if (window.location.pathname.startsWith("/u/")) {
  showScreen("coach", { skipScroll: true, skipHistory: true });
  loadCoachSession();
} else if (window.location.hash === "#score") {
  showScreen("score");
}
