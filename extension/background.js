import { nameKey } from "./window-names.js";

const host = "local.chrome_window_switcher";

chrome.runtime.onMessage.addListener((message, sender, respond) => {
  if (sender.url !== chrome.runtime.getURL("popup.html") || message?.kind !== "window-helper") {
    return;
  }

  chrome.runtime.sendNativeMessage(host, message.request).then(
    respond,
    (error) => respond({
      ok: false,
      error: /native messaging host not found/i.test(error.message)
        ? "helper_missing"
        : "helper_unavailable",
    }),
  );
  return true;
});

chrome.windows.onRemoved.addListener((windowId) => {
  chrome.storage.session.remove(nameKey(windowId)).catch(console.error);
}, { windowTypes: ["normal"] });
