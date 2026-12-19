# 事实清单

调研时间：2026-12-05。数据来自两边仓库、npm registry、本机已安装的 Hana server 产物。

## dsh-go（上游，起点）

- 仓库：https://github.com/ccch1mneyyy/dsh-Go
- 许可：AGPL-3.0
- 版本：v1.0.15（2026-11-10 发布）；仓库 2026-12-05 仍在推送
- 星标：38551（2026-12-05 API 读数）
- 平台：Android 8.0+（arm64 / x64），iOS 工程在 `app/ios`，鸿蒙在 `app/ohos`

### 架构（摘自 docs/architecture.md）

```text
Android App 进程（Flutter + Kotlin）
  Dart ui/ --Riverpod--> state/ --DshClient(packages/dsh_client)--> HTTP+WS
  MethodChannel/EventChannel --> Kotlin 原生层
    runtime/ PRoot 生命周期   phone/ 无障碍·Shizuku·ADB
    update/ pet/ notify/ files/ media/ voice/
                 |
                 v  127.0.0.1:3080
PRoot Ubuntu 24.04 用户态
  dsh web --patch ... --host 127.0.0.1 --port ...
    + 官方 DSH 引擎（runtime/patches 打过补丁）
    + dsh-go-bridge（Cordis 插件，/dsh-go/v1/*）
```

| 层 | 选型 |
|---|---|
| UI | Flutter 3.47（Dart 3.13）+ Riverpod 3 |
| 原生 | Android Kotlin（`app/android/`）；iOS Swift（`app/ios/Runner/`） |
| 客户端 | 纯 Dart `packages/dsh_client`，无 Flutter 依赖 |
| 本机运行时 | Android：Ubuntu 24.04 + Node，经 PRoot；iOS：NodeMobile |
| 桌面引擎 | Ubuntu 里跑 `dsh web`，App 通过 127.0.0.1:3080 说话 |

仓库地图要点：`app/`（Flutter 主体，ui 下 40 个子目录、聊天 123 个文件）、`packages/`（dsh_client / dsh_remote / dsh_tavern / dartssh2）、`runtime/`（build-runtime.sh、boot、bridge、patches、ios、ohos）、`sdk/plugin-kit`、`tooling/`。

## Hana（要搬上去的东西）

- 仓库：https://github.com/liliMozi/openhanako
- 许可：Apache-2.0
- 本机安装版本：1.5.118-beta（Windows x64）
- 引擎形态：独立 Node 进程（Hono HTTP + ws），本机监听 `0.0.0.0:42527`，LAN 模式
- 已确认 `GET /mobile/` 返回 200，返回完整 PWA（manifest / 图标 / 主题 / `mobile-*.js`）
- 手机端 API：`/api/mobile/bootstrap`、`/api/mobile/workbench`、`/api/mobile/workspace/*`、`/api/mobile/session-files/content-chunk`
- 配对：`devices.json` / `device-credentials.json` / `pairing-sessions.json`，走 `userCode` 与 `pairingSessionId` 的审批流
- 官方平台表：macOS / Windows / Linux x64 已支持；移动端 PWA v0；无 Android/arm64 安装包

### 引擎包（本机 artifacts/server/1.5.118-beta-win32-x64-...）

- 入口：`bootstrap.js`、`bundle/index.js`、`bundle/cli.js`
- 发行形态：`hana-server.exe`（Node 单文件，105 MB）+ 外挂 `node_modules`
- node_modules：370 个顶层包，207 MB
- Node 版本要求：`>=24.12.0 <25`（Hana 仓库 package.json engines）
- 构建脚本：`npm run build:server`、`build:server:open`；打包脚本 `build-standalone-server-artifact.mjs` 目前硬编码 `win32` / `x64`

### 原生模块清单（本机 x64 产物里实际存在的 .node）

| 模块 | 版本 | 来源 | arm64 Linux 状态 |
|---|---|---|---|
| @node-rs/jieba | 2.0.1 | win32-x64-msvc | npm 有 `linux-arm64-gnu` 与 `android-arm64` 平台包 |
| @firecrawl/anydoc | 0.1.2 | anydoc-win32-x64-msvc | 0.1.2 的 optionalDependencies 已含 `anydoc-linux-arm64-gnu` / `-musl` |
| sharp | 0.35.4 | @img/sharp-win32-x64 | 有 linux-arm64 预编译 |
| better-sqlite3 | 12.11.1 | `build/`（本地编译） | 有 `node-v137-linux-arm64` 预编译（GitHub release），免编译 |
| node-pty | 1.1.0 | `prebuilds/` | 无 linux 预编译，未编（启动不需要） |
| @earendil-works/pi-coding-agent | 0.84.4 | 包内原生件 | 包内 clipboard 有 linux-arm64 件；pi-tui 无 linux 件，设计内降级 |

结论：6 处原生依赖里，jieba / anydoc / sharp / better-sqlite3 与 pi-coding-agent 包内的 clipboard 有现成 arm64 件（12-19 实测）；只有 node-pty 没有 linux-arm64 预编译、未编。

## 本机环境

- Windows 10.0.26200，pwsh 7.6
- 无 Docker；WSL 未安装
- Hana server 由 Electron 拉起，本机 42527 正在服务
- dsh-go 参考副本：`D:\Hanako-workspace\dsh-go`（`--depth 1 --filter=blob:none --sparse`，sparse 尚未成功展开，只有根文件）
- 雷电模拟器 9：Android 9 / SDK 28 / x86_64 / kernel 4.4.146 / 6 vCPU / 6 GB；SELinux Permissive、ptrace_scope 无限制、adbd 不能 root

## 模拟器实测（2026-12-05）

完整记录见 `docs/milestones/M0-x64.md`。要点：

- PRoot 5.3.0 静态 + Ubuntu 24.04.3 + Node 24.23.0，在雷电 x86_64 上直接可用，不需要 root。
- Hana server 1.5.118-beta 产物在容器里完整启动，初始化 2.9 s，冷启动到 HTTP 200 为 9.1 s，RSS 364 MB。
- 换平台只需三步：`npm ci --os=linux --cpu=x64 --libc=glibc`、补 `better-sqlite3` 的 node-v137 prebuild、其余原样搬运。
- `node-pty` 1.1.0 没有 linux 预编译；`pi-tui` 无 linux 原生件但设计内降级。
- 产物端口为 39196，与本机 42527 不同，需要对 App 隐藏硬编码。

## App 内实测（2026-12-05/06）

- GeckoView 143（`geckoview-x86_64:143.0.20250908174027`）可加载 `/mobile/` 并完成登录、聊天（M1-shell）。
- 带 rootfs 的 debug APK 548.7 MB（x86_64 单 ABI，含 358 MB `rootfs.payload`）。
- 解压在雷电 9 上跑通（几秒内）；随后 PRoot 在 App 进程内 `ptrace(TRACEME)` 被拒（R8）。
- 真机：华为 BRE-AL80（Android 12，arm64-v8a），adb 可连，尚无 arm64 产物。

## 真机实测（2026-12-19）

- 雷电 9 的 TRACEME 拒绝边界：uid 9999 ok，10000+ EPERM（同一 su 上下文、caps 0）。真机 app 进程（uid 10240，untrusted_app_27，Seccomp 2）TRACEME ok。
- arm64 产物：ubuntu-base 24.04.3 arm64 + Node 24.23.0 linux-arm64 + Termux proot 5.1.107.105 aarch64 + hana-server 1.5.118-beta（linux-arm64）；`rootfs.payload` 354.6 MB gz；debug APK 446.9 MB。
- 真机流程：首次安装 → 解压 → PRoot → server（端口 37244）→ GeckoView `/mobile/` → 登录页 → 登录成功 → DeepSeek Flash 一次往返（「1+1 equals 2.」，stopReason=stop）。
- （14:53 时点）冷启动与内存当时未量；已知缺口：无前台服务、无 bubblewrap、node-pty 未编、`adb input tap` 点聊天输入框不聚焦。
- 15:25 拔线后用界面打字：自我介绍正常；「看看工作区里面有什么吧」触发 4 次思考 · 6 项操作（列出 4 个空目录，shell 被 bwrap 拦）；截图 `_lab/phone_ui_chat_intro.jpg` / `phone_ui_chat_workspace.jpg`。
- 12-19 下午：前台服务（HOME 30 s 后进程与 node 均在，/mobile/ 200）；硬链接展开后 payload 356.0 MB、APK 448.3 MB（上行 354.6 / 446.9 是展开前；改 asset 后不 clean 会变成 801 MB）；fresh install 37 s 到 server-info；已安装二次启动 ≈ 17.1 s；PSS 125 MB / RSS 180 MB；node RSS ≈ 170 MB；`unshare(CLONE_NEWUSER)` = EINVAL（无 user namespaces，bubblewrap 用不了）。

## x86_64 虚拟机测试台（BlissOS 15.9.2，2026-12-19 晚）

详录见 `docs/milestones/M1-x64-vm.md`。要点：

- VM：VirtualBox 7.2.6 `BlissOS15`（6 GB / 4 vCPU / VMSVGA / NAT，`adb,tcp,,5599,,5555`；VDI 16 GB 在 `_lab\vm\BlissOS15\`）；镜像 `Bliss-v15.9.2-x86_64-OFFICIAL-foss-20241011.iso`（sha256 `686d53f5…9739b`）。
- 客户机：Android 12L（SDK 32）、kernel `6.1.112-gloria-xanmod1`、`ro.debuggable=0`（无 root）、1024×768。
- 开机：VMSVGA 下默认项卡内核日志。实测能进系统的组合是「PC-Mode (Default) w/ FFMPEG」项 + 行尾追加 ` nomodeset HWACCEL=0`；参数同样是 `nomodeset HWACCEL=0` 的 ISO VM 项（Vbox/VMWare - No HW Acceleration）会卡，单加 nomodeset 也卡——有效因子未拆解。冷启动脚本 `_lab\vm\boot_bliss.ps1`，快照 `m1-x64-onboarded-20261219`。参数还没写进 grub.cfg（guest 无 root）。
- 屏幕会休眠（`mWakefulness=Asleep` 时截图全黑，`input keyevent 224` 唤醒）；Alt+F1 是只读启动日志控制台，不是 shell。
- 探针（x86_64）：app uid 10257，Seccomp 2，`ptrace(TRACEME)` ok（exit=0），`unshare(CLONE_NEWUSER)` EINVAL → PRoot 可用，bubblewrap 不可用（同真机）。
- x86_64 构建：`abiFilters x86_64` + `geckoview-x86_64:143.0.20250908174027` + `_lab\x64\rootfs-x64.payload`；APK 466,615,393 B。
- 全链路：装 → 初始化 UI（外观/身份/接模型 DeepSeek → deepseek-flash）→ 会话列表 → 发「In one short sentence, what is 1 plus 1?」→「1 加 1 等于 2。」；「初始化」流程在 VM 里的原生 Android-x86 环境首次跑通（arm64 真机尚未实跑）。
- 抓到并已修：`HanaClient.saveUtilityModels` 仍发 `utility_large`，1.5.118-beta 回 400（`shared model utility_large is no longer supported; set utility instead`）→ 只发 `utility`。
