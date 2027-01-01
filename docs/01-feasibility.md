# 可行性与风险

## 结论

引擎层可行，前端层是主要工作量。没有任何一项技术阻碍构成 go/no-go 级别的否决。

## 为什么可行

1. Hana server 是独立的 Node 进程，不依赖 Electron。Electron 只负责桌面壳与 spawn，引擎本身通过 HTTP/WS 对外。这正好是 dsh-go 的架构假设。
2. dsh-go 已经证明 Android 上 PRoot 用户态、Node 分发、前台服务、权限申请这条路可行（ADR-0008 之后只借它的 runtime 思路，不再 fork；M0 已实测 PRoot + Ubuntu + Node 直接跑起 Hana server）。
3. Hana 官方已经有 `/mobile/` PWA 作为前端之一，说明它的服务端 API 是按「非桌面客户端」设计的，SessionFile 也是统一文件身份。
4. 原生模块绝大多数有 arm64 预编译包；只有 node-pty 无 linux-arm64 预编译、未编（启动不需要）。

## 真实风险（按严重度）

### R1 前端语义不对齐（高）
dsh-go 的 Flutter 层深度绑定 DSH 的会话事件、插件协议、工具卡、审批模型。Hana 的模型是 session + SessionFile + show_card（HTML 卡片）+ workbench + 插件组件。

后果：不能「换个 baseURL」了事。M2（原生聊天）实际上是一次客户端重写，可复用的只有 UI 骨架、主题、输入框、连接管理。

缓解：M1 先用 GeckoView（ADR-0008）套 PWA，把「能用」和「好用」分开交付。

### R1b WebView 版本门槛（高，2026-12-05 实测新增）

Hana 的 PWA 用了 `Object.hasOwn`（Chrome 93）、`Array.prototype.findLast`（Chrome 97）等较新的 API。Android 9 自带的 WebView 是 91，直接打开会报「此区域暂时无法显示」，输入框区域渲染崩溃。

后果：M1 的 WebView 基线不能沿用 dsh-go 的 Android 8.0+。要么抬高 minSdk 并绑定系统 WebView 版本，要么在壳里注入 polyfill，要么等上游替换这两处 API。详见 `docs/milestones/M0-x64.md` 的「PWA 界面」一节。

补充（同日实测）：产物本身没问题。同一份 `/mobile/` 在现代 Chromium（本机 Edge 经 adb forward）下登录、聊天、消息气泡、MOOD 块全部正常。问题只在 WebView 91 这个运行环境。

处置（2026-12-19）：整页 `/mobile/` 用 GeckoView 固定版本绕过（ADR-0008，M1 已实现）；M2 表面改用系统 WebView（ADR-0015），老设备 WebView 版本不可控这条风险仍在（插件页 Vite ESM 未验）。

### R2 卡片与富内容渲染（中高）

Hana 的 `show_card` 输出是 HTML/SVG/完整文档，workbench 有文件预览（图片、PDF、Office）。Flutter 里没有直接对应的渲染器，M2 阶段需要逐条内嵌 WebView，性能和手势会打架。

缓解：卡片一律走 WebView 沙箱，不要试图用 Flutter 重画。

### R3 上游漂移（中高）

Hana 处于 beta，一周数个版本（当前 1.5.118-beta）。服务端 API 与 PWA 资源都带版本号，硬编码路径会随版本失效。

缓解：版本清单校验 + 显式兼容矩阵（App 版本串带 Hana 内核版本，ADR-0014）；引擎构建在 `hana-go-engine`（2026-12-19 建仓；CI `build-rootfs.yml` 2027-01-01 起从官方 HanaAgent 安装包抽 server 树构建，1.6.74-beta 产物已真机验证，定时未启）；当前 release 上的 rootfs 仍是 1.5.118-beta 手工产物。

### R4 法律（中）

dsh-go 是 AGPL-3.0，fork 后分发即触发源码开放义务；ADR-0008 已改为自建壳不 fork，App 仍自选 AGPL-3.0（ADR-0003）。Hana 是 Apache-2.0，可再分发，保留 NOTICE 与修改声明。

后果：一旦公开分发，整套 App 代码必须开源（自选的 AGPL）。自用不受影响。

### R5 体积与内存（中）

- Node 24 + Ubuntu rootfs + node_modules：首次安装约 600 MB 到 1 GB（rootfs.payload 356 MB，arm64 debug APK 448.3 MB）
- 内存已实测：Hana server node RSS ≈170 MB（arm64 真机；M0 x64 为 364 MB），app PSS 125 MB（含 GeckoView），叠加 PRoot
- 8 GB 手机可承受，但发热与小时级后台存活仍需实测；国产 ROM 的省电策略是主要敌人

### R6 Node 版本（低）

Hana 要求 `>=24.12 <25`，Node 官方提供 linux-arm64 tarball，PRoot 里可直接解压使用。风险在 glibc 兼容：Ubuntu 24.04 是 glibc 2.39，Node 官方 arm64 构建基于 glibc 2.28+，可用。

### R7 其他未验证项（2026-12-19 更新）

- ~~Hana server 在 arm64 Linux 上能否完整启动（bootstrap、native 模块加载、jieba 分词、sqlite 迁移）~~ 已消除（12-19 真机：arch=arm64 启动、jieba/sharp/anydoc/better-sqlite3 均加载，对话往返成功）
- `build-standalone-server-artifact.mjs` 只支持 win32/x64，需要扩展或绕过（已绕过：直接用 npm 装 arm64 依赖 + 脚本拼 rootfs）
- 桌面专属能力（Windows sandbox helper、computer use、MinGit）在 Linux/Android 上的降级路径（未在真机测）

### R8 App 进程内 PRoot 被拒（已解，2026-12-19）

2026-12-06 在雷电 9（x86_64 模拟器）上：App 进程里起 PRoot → `ptrace(TRACEME): Permission denied`。2026-12-19 查明：雷电 9 定制内核对 uid ≥ 10000（应用 uid 区间）的进程一律拒绝 `PTRACE_TRACEME`（9999 行，10000+ 不行；SELinux permissive、Seccomp 0、caps 全 0、同一上下文）。跟 proot 版本、wrapper、SELinux 无关。真机（华为 BRE-AL80，Android 12，arm64-v8a，untrusted_app_27）的 app 进程 TRACEME 正常，并在真机上跑通了完整链路（登录 + 模型往返）。

后果：雷电模拟器不能再用来验证 PRoot（只适合测 GeckoView 壳）；真机不受影响。详见 `docs/milestones/M1-shell.md` 12-19 节。

## 不做的事

- 不在手机上跑模型权重。推理始终走云端 provider。
- 不移植 Electron 桌面 UI。手机端是新的客户端，不是放大版桌面。
- 不承诺「一次做完」。按 M0→M3 分段，每段可独立交付。
