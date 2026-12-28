import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import {
  androidDownloadURL,
  betaAndroidDownloadURL,
  channels,
  copyCommand,
  installCommand,
  betaInstallCommand,
  betaDownloadURL,
  downloadURL,
  relayCommand,
  releasesURL,
  rewriteMirrorURL,
} from "./release.js";
import { SHOWCASE_SCENES, stepForElapsed } from "./showcase.js";

const read = (file) => readFile(new URL(file, import.meta.url), "utf8");

test("the download button points at the latest release asset and needs no per-release edit", async () => {
  const html = await read("./index.html");
  assert.equal(
    downloadURL,
    "https://github.com/wandapp/app/releases/latest/download/Wand-macOS-arm64.dmg",
  );
  assert.match(html, new RegExp(`id="download"[^>]*\\s+href="${downloadURL}"`.replace(/\./g, "\\.")));
  assert.doesNotMatch(html, /Wand-macOS-x64\.dmg/);
  assert.equal(androidDownloadURL, "https://github.com/wandapp/android/releases/latest/download/Wand-Android.apk");
  assert.match(html, new RegExp(`id="download-android"[^>]*\\s+href="${androidDownloadURL}"`.replace(/\./g, "\\.")));
  assert.match(releasesURL, /^https:\/\/github\.com\/wandapp\/app\/releases$/);
  for (const file of ["./index.html", "./main.js", "./release.js"]) {
    const text = await read(file);
    assert.doesNotMatch(text, /wandapp\.github\.io\/releases|macos-v\d|release\.json/);
  }
});

test("the page does not depend on the legacy feeds", async () => {
  const text = (await read("./main.js")) + (await read("./showcase.js")) + (await read("./index.html"));
  assert.doesNotMatch(text, /fetch\(/);
});

test("copy succeeds only after the clipboard accepts the exact text", async () => {
  let copied;
  await copyCommand(installCommand, {
    writeText: async (value) => {
      copied = value;
    },
  });
  assert.equal(copied, installCommand);
  await assert.rejects(copyCommand("command", null));
  await assert.rejects(
    copyCommand("command", {
      writeText: async () => {
        throw new Error("Denied");
      },
    }),
  );
});

test("the page exposes one automatic installation command without a manual start", async () => {
  const html = await read("./index.html");
  assert.equal(html.split(installCommand).length - 1, 1);
  assert.doesNotMatch(html, /wand-core start|install-app\.sh|先安装 Core|不会自动打开/);
});

test("the Beta channel runs the same installer with --beta and offers the Beta dmg", () => {
  assert.equal(betaInstallCommand, `${installCommand.replace(/\| sh$/, "| sh -s -- --beta")}`);
  assert.equal(betaDownloadURL, "https://github.com/wandapp/app/releases/download/beta/Wand-macOS-arm64.dmg");
  assert.equal(channels.beta.intelDownload, undefined);
  assert.equal(betaAndroidDownloadURL, "https://github.com/wandapp/android/releases/download/beta/Wand-Android.apk");
  assert.equal(channels.beta.androidDownload, betaAndroidDownloadURL);
  assert.deepEqual(Object.keys(channels), ["stable", "beta"]);
  assert.equal(channels.stable.command, installCommand);
  assert.equal(channels.beta.command, betaInstallCommand);
});

test("mirror host rewriting covers install, relay, and download asset URLs", () => {
  assert.equal(rewriteMirrorURL(installCommand, "wandapp.github.io"), installCommand);
  assert.equal(
    rewriteMirrorURL(installCommand, "wand.huniu.fun"),
    "curl -fsSL https://wand.huniu.fun/install.sh | sh",
  );
  assert.equal(
    rewriteMirrorURL(relayCommand, "wand.huniu.fun"),
    "curl -fsSL https://wand.huniu.fun/relay.sh | sh",
  );
  assert.equal(
    rewriteMirrorURL(downloadURL, "wand.huniu.fun"),
    "https://wand.huniu.fun/wandapp/app/releases/latest/download/Wand-macOS-arm64.dmg",
  );
  assert.equal(
    rewriteMirrorURL(androidDownloadURL, "wand.huniu.fun"),
    "https://wand.huniu.fun/wandapp/android/releases/latest/download/Wand-Android.apk",
  );
});

test("the page uses the interactive animated showcase instead of stale static screenshots or SwiftUI macOS claims", async () => {
  const html = await read("./index.html");
  assert.doesNotMatch(html, /screen-light\.webp|screen-dark\.webp|SwiftUI 绘制/);
  assert.match(html, /仅提供 Apple Silicon/);
  assert.ok(html.includes(relayCommand));
  for (const scene of SHOWCASE_SCENES) {
    assert.match(html, new RegExp(`id="scene-${scene.id}"`));
    assert.match(html, new RegExp(`data-scene-tab="${scene.id}"`));
  }
});

test("showcase step timeline advances monotonically across scene milestones", () => {
  assert.equal(SHOWCASE_SCENES.length, 4);
  for (const scene of SHOWCASE_SCENES) {
    assert.equal(stepForElapsed(0, scene.steps), 1);
    for (let i = 0; i < scene.steps.length; i += 1) {
      assert.equal(stepForElapsed(scene.steps[i], scene.steps), i + 1);
    }
    assert.equal(stepForElapsed(scene.durationMs, scene.steps), scene.steps.length);
  }
});

test("every installer accepts --beta and passes it on", async () => {
  assert.match(await read("./install.sh"), /sh "\$script" "\$@"/);
  for (const [file, feed] of [["./install-macos.sh", /app\/releases\/download\/beta\/\$FEED/], ["./install-linux.sh", /core\/releases\/download\/beta\/manifest\.json/]]) {
    const text = await read(file);
    assert.match(text, /--beta\) CHANNEL=beta/);
    assert.match(text, feed);
  }
});

test("installers wait for both services and retain the terminal-only legacy scope", async () => {
  for (const file of ["./install-macos.sh", "./install-linux.sh"]) {
    const text = await read(file);
    assert.match(text, /--restart-terminal/);
    assert.match(text, /--restart-services/);
    assert.match(text, /restartPending/);
    assert.match(text, /agentRestartPending/);
    assert.match(text, /state\/restart-services/);
    assert.match(text, /state\/peer/);
  }
});
