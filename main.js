import { channels, copyCommand, relayCommand, rewriteMirrorURL } from "./release.js";
import { initShowcase } from "./showcase.js";

const byId = (id) => document.getElementById(id);
const install = byId("install");
const code = byId("install-command");
const status = byId("copy-status");
const copy = byId("copy-install");
const download = byId("download");
const androidDownload = byId("download-android");
const relayCode = byId("relay-command");
const copyRelay = byId("copy-relay");
const relayStatus = byId("relay-status");
const themeToggle = byId("theme-toggle");
const tabs = [...document.querySelectorAll("[data-channel-option]")];
const macDownloadLinks = [...document.querySelectorAll('[data-download-role="macos"]')];
const androidDownloadLinks = [...document.querySelectorAll('[data-download-role="android"]')];

let channel = "stable";
const rewriteURL = (url) => rewriteMirrorURL(url, location.hostname);

function renderCommandWords(target, command) {
  if (!target) return;
  target.replaceChildren(
    ...command.split(" ").flatMap((word, i) => [
      ...(i ? [" "] : []),
      Object.assign(document.createElement("span"), { textContent: word }),
    ]),
  );
}

function selectChannel(next, focus = false) {
  channel = next;
  const c = channels[next];
  const command = rewriteURL(c.command);
  install.dataset.channel = next;
  history.replaceState(null, "", next === "beta" ? "#beta" : location.pathname + location.search);
  renderCommandWords(code, command);

  const macHref = rewriteURL(c.download);
  const androidHref = rewriteURL(c.androidDownload);
  if (download) download.href = macHref;
  if (androidDownload) androidDownload.href = androidHref;
  for (const link of macDownloadLinks) link.href = macHref;
  for (const link of androidDownloadLinks) link.href = androidHref;

  status.textContent = c.note;
  for (const tab of tabs) {
    const on = tab.dataset.channelOption === next;
    tab.setAttribute("aria-checked", String(on));
    tab.tabIndex = on ? 0 : -1;
    if (on && focus) tab.focus();
  }
}

for (const tab of tabs) {
  tab.addEventListener("click", () => selectChannel(tab.dataset.channelOption));
  tab.addEventListener("keydown", (event) => {
    if (!["ArrowLeft", "ArrowRight", "ArrowUp", "ArrowDown"].includes(event.key)) return;
    event.preventDefault();
    selectChannel(channel === "stable" ? "beta" : "stable", true);
  });
}

function bindCopyButton(button, codeEl, statusEl, getDefaultNote) {
  if (!button || !codeEl || !statusEl) return;
  let resetTimer = 0;
  button.addEventListener("click", async () => {
    if (button.disabled) return;
    button.disabled = true;
    button.setAttribute("aria-busy", "true");
    clearTimeout(resetTimer);
    try {
      await copyCommand(codeEl.textContent);
      button.dataset.state = "done";
      statusEl.textContent = "已复制，在终端粘贴运行。";
      resetTimer = setTimeout(() => {
        delete button.dataset.state;
        statusEl.textContent = getDefaultNote();
      }, 2400);
    } catch {
      const range = document.createRange();
      range.selectNodeContents(codeEl);
      const selection = window.getSelection();
      selection?.removeAllRanges();
      selection?.addRange(range);
      statusEl.textContent = "无法访问剪贴板。命令已选中，请按 ⌘C 或 Ctrl+C 复制。";
    } finally {
      button.disabled = false;
      button.removeAttribute("aria-busy");
    }
  });
}

bindCopyButton(copy, code, status, () => channels[channel].note);
bindCopyButton(copyRelay, relayCode, relayStatus, () => "");

// Rewrite relay command on fallback mirror too.
if (relayCode) {
  renderCommandWords(relayCode, rewriteURL(relayCommand));
}

// Appearance toggle: follows system preference by default, switches explicitly on click.
function currentTheme() {
  const explicit = document.documentElement.dataset.theme;
  if (explicit === "light" || explicit === "dark") return explicit;
  return window.matchMedia?.("(prefers-color-scheme: dark)").matches ? "dark" : "light";
}

function applyTheme(mode) {
  document.documentElement.dataset.theme = mode;
  try {
    localStorage.setItem("wand-site-theme", mode);
  } catch {
    // Ignore storage failures in restricted contexts.
  }
}

try {
  const saved = localStorage.getItem("wand-site-theme");
  if (saved === "light" || saved === "dark") {
    document.documentElement.dataset.theme = saved;
  }
} catch {
  // Ignore storage failures.
}

themeToggle?.addEventListener("click", () => {
  applyTheme(currentTheme() === "dark" ? "light" : "dark");
});

// `#beta` links straight to the Beta command.
selectChannel(location.hash === "#beta" ? "beta" : "stable");

// Start interactive animated showcase.
initShowcase(document);
