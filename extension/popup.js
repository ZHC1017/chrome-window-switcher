import { nameKey } from "./window-names.js";

const search = document.querySelector("#search");
const list = document.querySelector("#windows");
const count = document.querySelector("#count");
const scope = document.querySelector("#scope");
const feedback = document.querySelector("#feedback");
const empty = document.querySelector("#empty");
const rowTemplate = document.querySelector("#window-row");
const renameDialog = document.querySelector("#rename-dialog");
const nameInput = document.querySelector("#window-name");
const renameError = document.querySelector("#rename-error");
const cancelButton = document.querySelector("#cancel");
const saveButton = document.querySelector("#save");

const browserWindowFilter = { windowTypes: ["normal"] };
const scopeMessages = {
  helper_missing: "当前个人资料 · 安装 Mac 助手后可查看其他个人资料",
  automation_denied: "当前个人资料 · 请在 Mac 的「自动化」设置中允许助手控制 Chrome",
  helper_unavailable: "当前个人资料 · 无法连接 Mac 助手，请重新打开弹窗",
};

const actionMessages = {
  automation_denied: "请在 Mac 的「自动化」设置中允许助手控制 Chrome。",
  helper_missing: "请安装 Mac 助手，然后重新打开弹窗。",
  helper_unavailable: "暂时无法连接 Mac 助手，请重新打开弹窗。",
  chrome_unavailable: "无法联系 Chrome，请重新打开弹窗。",
  automation_failed: "Chrome 未能完成操作，请重试。",
  invalid_request: "窗口名称最多 60 个字符，且不能包含控制字符。",
};

let windows = [];
let reading = false;
let refreshAgain = false;
let refreshTimer;
let editingWindow;
let useNativeNames = false;
let switching = false;

async function refresh() {
  if (reading) {
    refreshAgain = true;
    return;
  }
  reading = true;

  try {
    const nativeList = helper({ action: "list" });
    const [localWindows, currentWindow] = await Promise.all([
      chrome.windows.getAll({ ...browserWindowFilter, populate: true }),
      chrome.windows.getCurrent(),
    ]);
    const local = new Map(localWindows.map((browserWindow) => [browserWindow.id, browserWindow]));
    const names = await chrome.storage.session.get(localWindows.map(({ id }) => nameKey(id)));
    const localRows = localWindows.map((browserWindow) => ({
      id: browserWindow.id,
      name: names[nameKey(browserWindow.id)] ?? "",
      minimized: browserWindow.state === "minimized",
      tabCount: browserWindow.tabs.length,
    }));

    if (!count.textContent) {
      scope.textContent = "正在读取其他个人资料…";
      showRows(localRows, local, currentWindow.id);
    }

    const all = await nativeList;
    useNativeNames = all.ok;
    scope.textContent = all.ok
      ? "全部 Chrome 个人资料"
      : scopeMessages[all.error] ?? scopeMessages.helper_unavailable;

    if (all.ok) {
      const byId = new Map(all.windows.map((item) => [item.id, item]));
      for (const row of localRows) {
        const item = byId.get(row.id);
        byId.set(row.id, { ...row, profile: item?.profile, name: item?.name || row.name });
      }
      showRows([...byId.values()], local, currentWindow.id);
    } else {
      showRows(localRows, local, currentWindow.id);
    }
  } catch (error) {
    console.error(error);
    if (!count.textContent) empty.hidden = true;
    showFeedback("无法读取窗口，请关闭弹窗后重试。");
  } finally {
    reading = false;
    if (refreshAgain) {
      refreshAgain = false;
      scheduleRefresh();
    }
  }
}

async function helper(request) {
  try {
    return await chrome.runtime.sendMessage({ kind: "window-helper", request })
      ?? { ok: false, error: "helper_unavailable" };
  } catch (error) {
    console.error(error);
    return { ok: false, error: "helper_unavailable" };
  }
}

function showRows(rows, local, currentId) {
  windows = rows.sort((a, b) => a.id - b.id).map((browserWindow, index) => ({
    ...browserWindow,
    defaultName: `窗口 ${index + 1}`,
    local: local.has(browserWindow.id),
    current: browserWindow.id === currentId,
    profile: browserWindow.profile || (local.has(browserWindow.id) ? "当前个人资料" : "其他个人资料"),
  }));
  count.textContent = `共 ${windows.length} 个窗口`;
  render();
}

function scheduleRefresh() {
  clearTimeout(refreshTimer);
  refreshTimer = setTimeout(refresh, 70);
}

function render() {
  const query = search.value.trim().toLocaleLowerCase();
  const rows = document.createDocumentFragment();
  const previouslyFocused = document.activeElement;
  const scrollTop = list.scrollTop;
  let nextFocus;

  for (const browserWindow of windows) {
    const name = browserWindow.name || browserWindow.defaultName;
    if (!name.toLocaleLowerCase().includes(query)
      && !browserWindow.profile.toLocaleLowerCase().includes(query)) continue;

    const row = rowTemplate.content.firstElementChild.cloneNode(true);
    row.dataset.current = browserWindow.current;
    const target = row.querySelector(".window-target");
    const edit = row.querySelector(".edit");
    target.dataset.windowId = browserWindow.id;
    edit.dataset.windowId = browserWindow.id;
    target.title = name;
    target.querySelector(".window-name").textContent = name;
    target.querySelector(".window-meta").textContent =
      `${browserWindow.profile} · ${browserWindow.tabCount} 个标签页`;
    target.querySelector(".window-state").textContent =
      browserWindow.current ? "当前" : browserWindow.minimized ? "已最小化" : "";
    edit.title = "重命名";
    edit.setAttribute("aria-label", `重命名 ${name}`);
    target.addEventListener("click", () => switchTo(browserWindow));
    edit.addEventListener("click", () => openRename(browserWindow));

    if (previouslyFocused?.dataset.windowId === target.dataset.windowId) {
      nextFocus = previouslyFocused.classList.contains("edit") ? edit : target;
    }
    rows.append(row);
  }

  empty.hidden = rows.childElementCount > 0;
  empty.textContent = windows.length ? "没有匹配的窗口" : "没有打开的浏览器窗口";
  list.replaceChildren(rows);
  list.scrollTop = scrollTop;
  nextFocus?.focus({ preventScroll: true });
}

async function switchTo(browserWindow) {
  if (switching) return;
  switching = true;
  feedback.hidden = true;

  try {
    if (browserWindow.local) {
      const target = await chrome.windows.get(browserWindow.id);
      const update = { focused: true };
      if (target.state === "minimized") update.state = "normal";
      await chrome.windows.update(browserWindow.id, update);
    } else {
      const result = await helper({ action: "focus", windowId: browserWindow.id });
      if (!result.ok) throw new Error(result.error);
    }
    window.close();
  } catch (error) {
    console.error(error);
    showFeedback(actionMessages[error.message] ?? "无法切换窗口，窗口可能已关闭。");
    await refresh();
  } finally {
    switching = false;
  }
}

function openRename(browserWindow) {
  editingWindow = browserWindow;
  nameInput.value = browserWindow.name;
  nameInput.placeholder = browserWindow.defaultName;
  renameError.hidden = true;
  renameDialog.showModal();
  nameInput.select();
}

async function saveName(event) {
  event.preventDefault();
  if (saveButton.disabled) return;

  const windowId = editingWindow.id;
  const name = nameInput.value.trim();
  const key = nameKey(windowId);
  saveButton.disabled = true;
  cancelButton.disabled = true;
  nameInput.readOnly = true;
  renameError.hidden = true;

  try {
    if (useNativeNames || !editingWindow.local) {
      const result = await helper({ action: "rename", windowId, name });
      if (!result.ok) throw new Error(result.error);
      await chrome.storage.session.remove(key);
    } else {
      await chrome.windows.get(windowId);
      if (name) {
        await chrome.storage.session.set({ [key]: name });
      } else {
        await chrome.storage.session.remove(key);
      }
    }
    feedback.hidden = true;
    renameDialog.close();
    await refresh();
  } catch (error) {
    console.error(error);
    renameError.textContent = actionMessages[error.message] ?? "无法保存名称，请确认该窗口仍然打开。";
    renameError.hidden = false;
  } finally {
    saveButton.disabled = false;
    cancelButton.disabled = false;
    nameInput.readOnly = false;
  }
}

function showFeedback(message) {
  feedback.textContent = message;
  feedback.hidden = false;
}

search.addEventListener("input", () => {
  if (count.textContent) render();
});
document.querySelector("#rename-form").addEventListener("submit", saveName);
cancelButton.addEventListener("click", () => renameDialog.close());
renameDialog.addEventListener("cancel", (event) => {
  if (saveButton.disabled) event.preventDefault();
});

chrome.windows.onCreated.addListener(scheduleRefresh, browserWindowFilter);
chrome.windows.onRemoved.addListener(scheduleRefresh, browserWindowFilter);
chrome.windows.onBoundsChanged.addListener(scheduleRefresh);
chrome.tabs.onCreated.addListener(scheduleRefresh);
chrome.tabs.onRemoved.addListener(scheduleRefresh);
chrome.tabs.onAttached.addListener(scheduleRefresh);
chrome.tabs.onDetached.addListener(scheduleRefresh);

refresh();
