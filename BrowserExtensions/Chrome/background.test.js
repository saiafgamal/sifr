// Run with: node --test BrowserExtensions/Chrome
const test = require("node:test");
const assert = require("node:assert");

const calls = [];
let reply = { ok: true, message: "Sent to Sifr" };
const listener = { addListener() {} };
global.chrome = {
  action: {
    onClicked: listener,
    setBadgeBackgroundColor: async () => {},
    setBadgeText: async ({ tabId, text }) => calls.push([tabId, text]),
    setTitle: async () => {},
  },
  runtime: {
    onInstalled: listener,
    sendNativeMessage: () => new Promise((resolve) => setImmediate(() => resolve(reply))),
  },
  commands: { onCommand: listener },
  contextMenus: { onClicked: listener },
  tabs: { onRemoved: listener, query: async () => [] },
};

const { save, statusOf } = require("./background.js");

test("a save goes idle, saving, saved, then back to idle", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  assert.equal(statusOf(1), "idle");
  const saving = save("https://example.com/a", "A", 1);
  assert.equal(statusOf(1), "saving");
  await saving;
  assert.equal(statusOf(1), "saved");
  assert.deepEqual(calls.filter(([tab]) => tab === 1).map(([, text]) => text), ["…", "✓"]);
  t.mock.timers.tick(2500);
  assert.equal(statusOf(1), "idle");
});

test("a second click while saving is ignored", async () => {
  let sent = 0;
  const original = chrome.runtime.sendNativeMessage;
  chrome.runtime.sendNativeMessage = () => {
    sent += 1;
    return original();
  };
  const first = save("https://example.com/b", "B", 2);
  const second = save("https://example.com/b", "B", 2);
  await Promise.all([first, second]);
  chrome.runtime.sendNativeMessage = original;
  assert.equal(sent, 1);
});

test("an old timer does not clear a newer status", async (t) => {
  t.mock.timers.enable({ apis: ["setTimeout"] });
  reply = { ok: false, message: "Sifr could not be opened." };
  await save("https://example.com/c", "C", 3);
  assert.equal(statusOf(3), "failed");
  t.mock.timers.tick(9000);
  reply = { ok: true, message: "Sent to Sifr" };
  await save("https://example.com/c", "C", 3);
  assert.equal(statusOf(3), "saved");
  t.mock.timers.tick(1500); // the failed status's 10 s timer fires here
  assert.equal(statusOf(3), "saved");
  t.mock.timers.tick(1000);
  assert.equal(statusOf(3), "idle");
});

test("a page that is not a web address fails without calling Sifr", async () => {
  await save("chrome://extensions", "Extensions", 4);
  assert.equal(statusOf(4), "failed");
});
