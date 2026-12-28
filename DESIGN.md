---
name: Wand website
description: Install-first Wand II official site with animated interactive workbench showcase, light and dark
colors:
  paper: "#ffffff"
  canvas: "#f5f5f7"
  surface: "#efeff4"
  elevated: "#ffffff"
  well: "#e5e5ea"
  ink: "#1d1d1f"
  ink-2: "#3a3a40"
  muted: "#6e6e73"
  faint: "#76767d"
  line: "#e5e5ea"
  accent: "#0066cc"
  accent-soft: "#ebf3ff"
  green: "#1e8e49"
  amber: "#b85d00"
  red: "#d92d20"
  focus: "#245dc2"
  selection: "#d6e4f7"
  cmd-bg: "#151518"
  cmd-ink: "#f5f5f7"
  cmd-muted: "#8e8e93"
  cmd-line: "#2a2a2f"
  dark-paper: "#0c0c0e"
  dark-canvas: "#121215"
  dark-surface: "#1b1b1f"
  dark-elevated: "#191a1e"
  dark-ink: "#f5f5f7"
  dark-muted: "#98989d"
  dark-faint: "#8a8a93"
  dark-line: "#25262b"
  dark-accent: "#409cff"
  dark-green: "#30d158"
  dark-amber: "#ff9f0a"
typography:
  display:
    fontFamily: "-apple-system, BlinkMacSystemFont, \"SF Pro Display\", \"PingFang SC\", \"Segoe UI\", sans-serif"
    fontSize: "clamp(52px, 7.2vw, 88px)"
    fontWeight: 700
    lineHeight: 1
    letterSpacing: "-0.045em"
  lead:
    fontSize: "clamp(17px, 1.9vw, 20px)"
    lineHeight: 1.58
  headline:
    fontSize: "28px"
    fontWeight: 660
    letterSpacing: "-0.03em"
  body:
    fontSize: "14.5px"
    lineHeight: 1.8
  small:
    fontSize: "13px"
  code:
    fontFamily: "\"SF Mono\", ui-monospace, SFMono-Regular, Menlo, monospace"
    fontSize: "14.5px"
rounded:
  compact: "8px"
  segment: "10px"
  command: "14px"
  window: "16px"
  ios-card: "20px"
  pill: "999px"
spacing:
  small: "8px"
  medium: "16px"
  gutter: "32px"
  section: "96px"
---

# Design System: Wand II Website

## Overview

**Creative North Star: "Wand II, with the clarity of Apple Notes, Linear, and Apple Liquid Glass"**

The site stays install-first while reflecting the full Wand II product: Rune native macOS workbench (Rust + Metal, Apple Silicon only), persistent split-daemon Core (`sessiond`, `agentd`, `gatewayd`), iOS & Android mobile continuity, and self-hosted zero-knowledge `wand-relay`. Static outdated screenshots are replaced by a four-scene interactive animated showcase rendered natively in HTML, CSS, and ES modules so it stays razor-sharp across light/dark schemes and all DPIs.

## Colors & Surfaces

Runtime source of truth: `styles.css :root` (light) with automatic `@media (prefers-color-scheme: dark)` and explicit `data-theme="light"|"dark"` override from the header appearance toggle. Hierarchy comes from pure-white elevated surfaces (`#ffffff` / `#191a1e`) resting on quiet neutral bands (`#f5f5f7` / `#121215`) with crisp hairlines and subtle top-lit specular borders — zero neon glow, background grids, or boxy outlines.

## Layout

Container `1184px` with `32px` gutters (`20px` under `640px`).
1. Sticky frosted header (`64px`) with `Wand II` wordmark, quiet anchor links, Releases link, and light/dark toggle.
2. Centered install-first hero (`748px` install block): 正式版 / Beta sliding switch, dark command bar, status line, and honest quick-download strip (`macOS · Apple Silicon`, `iOS · TestFlight`, `Android · APK`, explicitly stating no Intel macOS build).
3. Full-bleed stage band (`#showcase`, `1080px` theater) hosting the four-scene interactive animated showcase with segmented scene tabs, playback progress indicator, pause/play control, and scene caption.
4. Hairline four-column capabilities strip (`Rust + Metal 原生桌面端`, `终端与对话独立常驻`, `端到端加密与零知识中继`, `全平台接力与硅基员工`).
5. Hairline platform & download matrix (`macOS Apple Silicon`, `Linux 主机`, `iOS / iPadOS`, `Android`) plus compact `wand-relay` self-hosting command strip.
6. Hairline `1fr 2.2fr` guide `dl` answering encryption, macOS architecture, Linux setup, multi-host pairing/relay, and updates.

## Motion & Accessibility

- Choreographed step state machine (`showcase.js`, `data-step="1..4"`) with GPU-composited transitions, one active spinner maximum on screen, and auto-pause when off-screen (`IntersectionObserver`) or hidden (`visibilitychange`).
- Interactive controls inside scenes (`批准执行` on iPhone, host switcher in multi-host view) respond immediately to clicks.
- Under `prefers-reduced-motion: reduce`, animations and auto-advance stop and every scene renders directly at its completed final state (`data-step="4"`).
- Full keyboard navigation on `role="radiogroup"` and `role="tablist"`, `forced-colors: active` contrast fallback, and clean print layout.

## Do's and Don'ts

- Do preserve the double-cat mark (`assets/brand-mark.svg`) via CSS mask as the `II` of `Wand II` everywhere.
- Do keep every platform claim truthful: macOS currently provides Apple Silicon (`arm64`) only; no Intel DMG link; macOS desktop client is Rust + Metal (Rune), not SwiftUI.
- Do mark the interactive theater honestly as `界面与交互示意`.
- Don't add runtime dependencies, frameworks, external fonts, telemetry, or `fetch()` calls.
