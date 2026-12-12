# Wand 官网

独立静态官网：https://wandapp.github.io 。无框架、无运行时依赖，不连接用户的 Core、不读取登录信息。

## 本地开发

Node 22+：

```sh
npm run check
npm test
npm run build
python3 -m http.server 4173 --directory dist --bind 127.0.0.1
```

## 发布

`.github/workflows/test.yml` 在推送和 PR 上跑检查、测试与构建；GitHub Pages 使用 `pages.yml`，从 `main` 构建发布。Pages 的 Source 设为 GitHub Actions。该设置与仓库公开权限由项目发布流程管理。

Apple Silicon 和 Intel 下载按钮分别指向 `https://github.com/wandapp/app/releases/latest/download/Wand-macOS-<架构>.dmg`，架构为 `arm64` 或 `x64`，页面不读取任何发布清单，发布不需要改本仓库。GitHub 的 Release 资产不带 CORS 头，页面无法在浏览器里读版本号，所以不显示版本。

发布物在公开仓库 `wandapp/app`（App）和 `wandapp/core`（Core、网页），流程见根仓库 `release/README.md`。本站不再托管更新源。

`release.json` 与 `core/<通道>/manifest.json(.sig)` 是旧版桥接文件：已安装的 0.4.x App 和主机仍读取它们，构建时原样复制进 `dist/`，页面不使用；只在发桥接版本时更新。

首屏提供下载 App 与一条 curl 命令两种入口：`curl -fsSL https://wandapp.github.io/install.sh | sh`。macOS 安装完整 App，登录后自动启动；服务器安装器负责系统服务，无需用户另行安装 Core 或运行 start。

安装脚本由本仓库维护，构建时进入 `dist/`：

- `install.sh`：按系统转发到下面两个脚本。
- 三个安装脚本都接受 `--beta`：`curl -fsSL https://wandapp.github.io/install.sh | sh -s -- --beta` 改用固定标签 `beta` 的 Release（最新构建，正式版或 Beta），并把之后的自动更新通道设为 Beta（Core 写 `state/channel`，Mac App 写 `wand.beta`）；不加参数则回到正式版通道，已装的 Beta 若比最新正式版新就保留不降级。页面上的「正式版 / Beta」切换显示两条命令，`#beta` 直接打开 Beta。
- `install-macos.sh`：Mac 上的 Wand 是 App 加它内置的 Core，脚本按硬件选择 Apple Silicon 的 `release.json` 或 Intel 的 `release-x64.json`（正式 `https://github.com/wandapp/app/releases/latest/download/<清单>`，`--beta` 为 `releases/download/beta/<清单>`；schema 2：`version`、`build`、`url`、`sha256`、`notarized`），不写死版本。已装的 App 比它旧就更新：已有 `/Applications/Wand.app` 时就地更新，否则装到 `~/Applications`；正式版要求 `notarized` 为 true，URL 必须是 `https://github.com/wandapp/app/releases/download/v<版本>/Wand-macOS-<架构>.dmg` 形状，dmg 按 `sha256` 校验，并保留签名要求、spctl、Bundle ID、版本与构建号核对、备份回滚；App 正在运行时先正常退出再替换；仍被后台进程引用或引用状态不明的备份保留。当前 `Wand Helper.app/Contents/MacOS` 与旧裸程序目录均能识别，复制安装保留整个已签名 Helper。比发布版新的本地构建保留不降级。然后把更新源设为官方通道（写 Core 的 `state/channel`、删除 `state/peer` 与 App 的 `wand.appSource`），用 App 内置 Core 的 `install.sh --link --updates external --associate dev.wandapp.macos --restart-services` 原地安装，等 gatewayd 以内置构建应答、终端和对话服务都不再落后、确认记录已完成（终端执行中断后恢复，对话执行中断但记录保留）才打开 App；2 分钟内没有全部换新就报错。`WAND_RELEASE_URL` 可覆盖 release.json 位置（仅测试；file:// 只经此变量接受），`WAND_PRINT_PLAN=1` 只打印解析结果。
- `install-linux.sh`：读取 `https://github.com/wandapp/core/releases/latest/download/manifest.json`，地址必须是 `https://github.com/wandapp/core/releases/download/v<版本>/wand-core-<版本>-<平台>.tar.gz` 形状，按架构取 `core.artifacts["linux-x64"|"linux-arm64"]`，校验 sha256 与大小后运行包内 `install.sh`（systemd 服务 `wand-core-sessiond` / `wand-core-agentd` / `wand-core-gatewayd`，前缀 `/opt/wand-core`）。该平台尚未发布时直接失败且不改动系统。首次安装前无法验证清单签名（信任公钥在包内），依赖 HTTPS 与清单中的 sha256；之后的更新由已安装的 updater 验签。首次安装时，`WAND_PORT` 指定端口（默认 3210），`WAND_SERVICE_USER` 指定非 root 服务用户。不指定时，普通用户经 sudo 安装后服务仍使用该用户，root 直接安装则使用 `wand`。重跑安装命令保留已有服务用户、端口和网页账号。安装器检查 systemd 服务及 Web 首页，成功后打印 SSH 转发命令和浏览器地址；无终端提示时可在转发后的页面创建首个账号。发现旧版 `/opt/wand` 或 `wand-scheduler` 时不改动，只提示端口冲突。安装后删除 `state/peer`（回到官方更新源），包内安装器支持时传 `--restart-services`，等 gatewayd 以精确版本/build 应答、终端和对话服务均不再落后且确认记录已完成才结束；恢复失败不能当作更新成功。旧包只有 `--restart-terminal` 时保留终端范围，并明确说明对话服务未验证换新。`WAND_MANIFEST_URL`、`WAND_PLATFORM`、`WAND_PRINT_PLAN=1` 仅用于测试。

版本不再写进脚本，也不写进页面。iOS 只链接到经 App Store Connect 核实的 New Wand 外测组 TestFlight 公开邀请，不提供 OTA；构建是否可用以 TestFlight 为准。macOS 与 Core 的备用下载入口为各自的 GitHub Releases。

本页终端是标明“连接示意”的虚构示例，没有使用私密会话截图。品牌 SVG 复制自项目 `frontend/src/brand-mark.svg`，保持同源轮廓。
