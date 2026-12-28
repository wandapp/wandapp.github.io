# Wand 官网

独立静态官网：https://wandapp.github.io （镜像：https://wand.huniu.fun ）。无框架、无运行时依赖，不连接用户的 Core、不读取登录信息。

## 本地开发

Node 22+：

```sh
npm run check
npm test
npm run build
python3 -m http.server 4173 --directory dist --bind 127.0.0.1
```

## 结构与模块

- `index.html`：安装优先页面骨架、四幕动画交互演示舞台、全平台矩阵与说明。
- `styles.css`：对齐全局与各端设计规范的浅色 / 深色视觉系统、动画场景样式、响应式布局与可访问性（`prefers-reduced-motion`、`forced-colors`）。
- `release.js`：固定 GitHub Releases 下载地址、安装命令、`relay.sh` 命令、正式版 / Beta 通道与 `wand.huniu.fun` 镜像地址改写。
- `showcase.js`：四幕交互动画编排状态机（AI 编程与终端、手机接力审批、多主机常驻、端到端加密），支持键盘切换、暂停/继续、离屏自动暂停与减弱动态效果降级。
- `main.js`：通道切换（`#beta` 哈希同步）、镜像重写、命令复制（含剪贴板拒绝回退选中）与浅色/深色外观切换。
- `assets/brand-mark.svg`：同源双猫品牌轮廓（作为 `Wand II` 的 `II` 渲染）。

## 发布与下载约定

`.github/workflows/test.yml` 在推送和 PR 上跑检查、测试与构建；GitHub Pages 使用 `pages.yml`，从 `main` 构建发布。

- **macOS**：当前仅提供 Apple Silicon（`arm64`）安装包，下载按钮指向 `https://github.com/wandapp/app/releases/latest/download/Wand-macOS-arm64.dmg`（Beta 通道指向 `releases/download/beta/Wand-macOS-arm64.dmg`），不提供 Intel（`x64`）下载入口。
- **Android**：APK 下载按钮指向 `https://github.com/wandapp/android/releases/latest/download/Wand-Android.apk`（Beta 通道指向 `releases/download/beta/Wand-Android.apk`）。
- **iOS**：链接到经 App Store Connect 核实的 New Wand 外测组 TestFlight 公开邀请，不提供 OTA。
- **页面不调用 `fetch()` 读取清单**；在 `wand.huniu.fun` 镜像访问时，脚本自动将安装命令与下载链接改写至镜像源。
- `release.json` 与 `core/<通道>/manifest.json(.sig)` 是旧版桥接文件：已安装的 0.4.x App 和主机仍读取它们，构建时原样复制进 `dist/`，页面不使用；只在发桥接版本时更新。

## 安装脚本

安装脚本由本仓库维护，构建时进入 `dist/`：

- `install.sh`：按系统转发到 `install-macos.sh` 或 `install-linux.sh`，并发竞速官方源与 `wand.huniu.fun` 镜像。
- 三个安装脚本都接受 `--beta`：`curl -fsSL https://wandapp.github.io/install.sh | sh -s -- --beta` 切换至 Beta 通道。
- `install-macos.sh`：安装签名（正式版经公证）`Wand.app` 并原地部署内置 Core，等待 gatewayd、sessiond 与 agentd 全部换新后打开 App。
- `install-linux.sh`：读取 Core 清单并校验 sha256 与体积，安装 `wand-core-sessiond` / `wand-core-agentd` / `wand-core-gatewayd` 为 systemd 服务（`/opt/wand-core`，默认端口 3210）。
- `relay.sh`：一键安装并启动自建零知识中继 `wand-relay`（Linux systemd / macOS launchd）。

页面中的交互动画均为标明「界面与交互示意」的虚构示例，不包含任何私密主机、路径或真实会话数据。
