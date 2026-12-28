export const SHOWCASE_SCENES = [
  {
    id: "agent",
    durationMs: 7600,
    steps: [0, 1150, 2900, 5000],
    caption:
      "界面与交互示意 · Rune 原生工作台在同屏内驱动结构化 Agent 对话、代码变更与常驻终端。",
  },
  {
    id: "mobile",
    durationMs: 7600,
    steps: [0, 1250, 3600, 5400],
    caption:
      "界面与交互示意 · 主机遇到待确认操作时，iPhone 灵动岛即时提醒，点按批准即可远程继续执行。",
  },
  {
    id: "hosts",
    durationMs: 7600,
    steps: [0, 1500, 3600, 5300],
    caption:
      "界面与交互示意 · gatewayd 升级切换不影响 sessiond 与 agentd，本机与远程 Linux 主机同屏并行。",
  },
  {
    id: "e2ee",
    durationMs: 7600,
    steps: [0, 1500, 3400, 5400],
    caption:
      "架构与交互示意 · Noise IK 校验主机静态公钥并协商临时密钥，自建 wand-relay 全程仅转发密文。",
  },
];

export function stepForElapsed(elapsedMs, steps) {
  let step = 1;
  for (let i = 0; i < steps.length; i += 1) {
    if (elapsedMs >= steps[i]) step = i + 1;
  }
  return step;
}

export function initShowcase(root = document) {
  const theater = root.getElementById("theater");
  const caption = root.getElementById("showcase-caption");
  const playbackBtn = root.getElementById("showcase-playback");
  const tabs = [...root.querySelectorAll("[data-scene-tab]")];
  const panels = [...root.querySelectorAll("[data-scene]")];
  if (!theater || !tabs.length || !panels.length) return null;

  const sceneMap = new Map(SHOWCASE_SCENES.map((s) => [s.id, s]));
  const panelMap = new Map(panels.map((p) => [p.dataset.scene, p]));
  const tabMap = new Map(tabs.map((t) => [t.dataset.sceneTab, t]));
  const reducedMotionQuery = globalThis.matchMedia?.("(prefers-reduced-motion: reduce)");

  let activeIndex = 0;
  let elapsedMs = 0;
  let lastTick = 0;
  let rafId = 0;
  let userPaused = false;
  let visibleInViewport = true;
  let pageHidden = document.hidden;

  function activeScene() {
    return SHOWCASE_SCENES[activeIndex];
  }

  function shouldAnimate() {
    return !userPaused && !reducedMotionQuery?.matches && visibleInViewport && !pageHidden;
  }

  function updatePlaybackButton() {
    if (!playbackBtn) return;
    const paused = userPaused || Boolean(reducedMotionQuery?.matches);
    playbackBtn.setAttribute("aria-pressed", String(paused));
    playbackBtn.setAttribute("aria-label", paused ? "继续动画演示" : "暂停动画演示");
  }

  function applyProgress(progress) {
    const clamped = Math.max(0, Math.min(1, progress));
    for (const tab of tabs) {
      const bar = tab.querySelector(".tab-progress > span");
      if (!bar) continue;
      const isCurrent = tab.dataset.sceneTab === activeScene().id;
      bar.style.setProperty("--progress", isCurrent ? String(clamped) : "0");
    }
  }

  function renderStep() {
    const scene = activeScene();
    const panel = panelMap.get(scene.id);
    if (!panel) return;
    const step = reducedMotionQuery?.matches
      ? scene.steps.length
      : stepForElapsed(elapsedMs, scene.steps);
    if (panel.dataset.step !== String(step)) {
      panel.dataset.step = String(step);
    }
    applyProgress(reducedMotionQuery?.matches ? 1 : elapsedMs / scene.durationMs);
  }

  function activateScene(index, { focus = false, startAtMs = 0 } = {}) {
    activeIndex = (index + SHOWCASE_SCENES.length) % SHOWCASE_SCENES.length;
    elapsedMs = startAtMs;
    lastTick = 0;
    const current = activeScene();
    theater.dataset.activeScene = current.id;

    for (const [id, panel] of panelMap) {
      const on = id === current.id;
      panel.dataset.active = String(on);
      if (!on) panel.dataset.step = "1";
    }

    for (const [id, tab] of tabMap) {
      const on = id === current.id;
      tab.setAttribute("aria-selected", String(on));
      tab.tabIndex = on ? 0 : -1;
      if (on && focus) tab.focus();
    }

    if (caption) caption.textContent = current.caption;
    renderStep();
    syncLoop();
  }

  function tick(now) {
    rafId = 0;
    if (!shouldAnimate()) return;
    if (lastTick > 0) {
      const delta = Math.min(now - lastTick, 120);
      elapsedMs += delta;
    }
    lastTick = now;

    const current = activeScene();
    if (elapsedMs >= current.durationMs) {
      activateScene(activeIndex + 1);
      return;
    }

    renderStep();
    rafId = requestAnimationFrame(tick);
  }

  function syncLoop() {
    updatePlaybackButton();
    if (shouldAnimate()) {
      if (!rafId) {
        lastTick = 0;
        rafId = requestAnimationFrame(tick);
      }
    } else if (rafId) {
      cancelAnimationFrame(rafId);
      rafId = 0;
      lastTick = 0;
    }
  }

  // Tab selection + full keyboard navigation
  tabs.forEach((tab, index) => {
    tab.addEventListener("click", () => {
      activateScene(index);
    });
    tab.addEventListener("keydown", (event) => {
      if (event.key === "ArrowRight") {
        event.preventDefault();
        activateScene(index + 1, { focus: true });
      } else if (event.key === "ArrowLeft") {
        event.preventDefault();
        activateScene(index - 1, { focus: true });
      } else if (event.key === "Home") {
        event.preventDefault();
        activateScene(0, { focus: true });
      } else if (event.key === "End") {
        event.preventDefault();
        activateScene(tabs.length - 1, { focus: true });
      }
    });
  });

  // Play / Pause control
  playbackBtn?.addEventListener("click", () => {
    if (reducedMotionQuery?.matches) return;
    userPaused = !userPaused;
    syncLoop();
  });

  // Interactive micro-actions inside scenes
  const approveBtn = root.getElementById("demo-approve-btn");
  approveBtn?.addEventListener("click", () => {
    const mobileIdx = SHOWCASE_SCENES.findIndex((s) => s.id === "mobile");
    if (mobileIdx === -1) return;
    const mobileScene = sceneMap.get("mobile");
    if (activeIndex !== mobileIdx) {
      activateScene(mobileIdx, { startAtMs: mobileScene.steps[2] });
    } else {
      elapsedMs = Math.max(elapsedMs, mobileScene.steps[2]);
      renderStep();
    }
  });

  const hostButtons = [...root.querySelectorAll("[data-demo-host]")];
  for (const btn of hostButtons) {
    btn.addEventListener("click", () => {
      const hostsIdx = SHOWCASE_SCENES.findIndex((s) => s.id === "hosts");
      if (hostsIdx === -1) return;
      const hostsScene = sceneMap.get("hosts");
      for (const b of hostButtons) {
        b.classList.toggle("is-active", b === btn);
      }
      const targetStep = btn.dataset.demoHost === "mac" ? 3 : 1;
      elapsedMs = hostsScene.steps[targetStep];
      renderStep();
    });
  }

  // Pause when off-screen or tab hidden
  if (typeof IntersectionObserver !== "undefined") {
    const observer = new IntersectionObserver(
      (entries) => {
        visibleInViewport = entries.some((entry) => entry.isIntersecting);
        syncLoop();
      },
      { threshold: 0.15 },
    );
    observer.observe(theater);
  }

  document.addEventListener("visibilitychange", () => {
    pageHidden = document.hidden;
    syncLoop();
  });

  reducedMotionQuery?.addEventListener?.("change", () => {
    renderStep();
    syncLoop();
  });

  activateScene(0);
  return { activateScene, getActiveScene: () => activeScene().id };
}
