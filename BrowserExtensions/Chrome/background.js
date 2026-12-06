const HOST = "org.sifrapp.sifr";

function isWebURL(value) {
  try {
    const url = new URL(value);
    return url.protocol === "http:" || url.protocol === "https:";
  } catch {
    return false;
  }
}

// The toolbar button of each tab is a small state machine:
//
//   idle ──click──▶ saving ──▶ saved ──(2.5 s)──▶ idle
//                          └─▶ failed ──(10 s)──▶ idle
//
// A click while a tab is saving is ignored, so one article is never sent twice.
const STATUS = {
  idle: { badge: "", color: null, clearAfterMs: null },
  saving: { badge: "…", color: "#6B7280", clearAfterMs: null },
  saved: { badge: "✓", color: "#B77900", clearAfterMs: 2500 },
  failed: { badge: "!", color: "#B42318", clearAfterMs: 10000 },
};
const IDLE_TITLE = "Save this page to Sifr";

// tabId -> { state, version }. The version lets a timer tell whether the
// status it was meant to clear is still the one on screen.
const tabStatus = new Map();

function statusOf(tabId) {
  return tabStatus.get(tabId)?.state ?? "idle";
}

async function setStatus(tabId, state, message) {
  const version = (tabStatus.get(tabId)?.version ?? 0) + 1;
  tabStatus.set(tabId, { state, version });
  const { badge, color, clearAfterMs } = STATUS[state];
  try {
    if (color) await chrome.action.setBadgeBackgroundColor({ tabId, color });
    await chrome.action.setBadgeText({ tabId, text: badge });
    await chrome.action.setTitle({ tabId, title: message || IDLE_TITLE });
  } catch {
    // The tab was closed while its status was changing.
  }
  if (clearAfterMs !== null) {
    setTimeout(() => {
      if (tabStatus.get(tabId)?.version === version) setStatus(tabId, "idle");
    }, clearAfterMs);
  }
}

async function save(url, title, tabId) {
  if (statusOf(tabId) === "saving") return;
  if (!isWebURL(url)) {
    await setStatus(tabId, "failed", "This is not a web article");
    return;
  }
  await setStatus(tabId, "saving", "Saving to Sifr…");
  try {
    const response = await chrome.runtime.sendNativeMessage(HOST, { url, title });
    const ok = response?.ok === true;
    await setStatus(tabId, ok ? "saved" : "failed", response?.message || "Sifr did not respond");
  } catch (error) {
    await setStatus(tabId, "failed", `Sifr connection failed: ${error.message}`);
  }
}

async function saveActiveTab() {
  const [tab] = await chrome.tabs.query({ active: true, currentWindow: true });
  if (tab?.id !== undefined) await save(tab.url, tab.title, tab.id);
}

chrome.runtime.onInstalled.addListener(() => {
  chrome.contextMenus.removeAll(() => {
    chrome.contextMenus.create({ id: "sifr-page", title: "Save page to Sifr", contexts: ["page"] });
    chrome.contextMenus.create({ id: "sifr-link", title: "Save link to Sifr", contexts: ["link"] });
  });
});

chrome.action.onClicked.addListener((tab) => {
  if (tab.id !== undefined) save(tab.url, tab.title, tab.id);
});

chrome.commands.onCommand.addListener((command) => {
  if (command === "save-to-sifr") saveActiveTab();
});

chrome.contextMenus.onClicked.addListener((info, tab) => {
  const url = info.menuItemId === "sifr-link" ? info.linkUrl : info.pageUrl;
  if (tab?.id !== undefined) save(url, tab.title, tab.id);
});

chrome.tabs.onRemoved.addListener((tabId) => tabStatus.delete(tabId));

if (typeof module !== "undefined") module.exports = { isWebURL, save, statusOf, STATUS };
