const HOST = "org.sifrapp.sifr";

function isWebURL(value) {
  try {
    const url = new URL(value);
    return url.protocol === "http:" || url.protocol === "https:";
  } catch {
    return false;
  }
}

async function showStatus(tabId, ok, message) {
  await chrome.action.setBadgeBackgroundColor({ tabId, color: ok ? "#B77900" : "#B42318" });
  await chrome.action.setBadgeText({ tabId, text: ok ? "✓" : "!" });
  await chrome.action.setTitle({ tabId, title: message });
  setTimeout(() => {
    chrome.action.setBadgeText({ tabId, text: "" }).catch(() => {});
    chrome.action.setTitle({ tabId, title: "Save this page to Sifr" }).catch(() => {});
  }, ok ? 2500 : 10000);
}

async function save(url, title, tabId) {
  if (!isWebURL(url)) {
    await showStatus(tabId, false, "This is not a web article");
    return;
  }
  try {
    const response = await chrome.runtime.sendNativeMessage(HOST, { url, title });
    const ok = response?.ok === true;
    await showStatus(tabId, ok, response?.message || "Sifr did not respond");
  } catch (error) {
    await showStatus(tabId, false, `Sifr connection failed: ${error.message}`);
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

if (typeof module !== "undefined") module.exports = { isWebURL };
