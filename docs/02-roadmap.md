# 路线与验收

## M0 引擎落地（go/no-go）

目标：Hana server 在 arm64 Linux 上完整启动，`/mobile/` 与 `/api/mobile/bootstrap` 正常。

步骤：
1. 取 Hana 源码（Apache-2.0），Node 24.12 arm64。
2. `npm ci`，处理原生模块：优先装 `linux-arm64-gnu` 平台包；`better-sqlite3` 与 `node-pty` 走 node-gyp 编译（需要 build-essential、python3）。（实际：better-sqlite3 用 `node-v137-linux-arm64` 预编译；仅 node-pty 未编）
3. 核 `@earendil-works/pi-coding-agent` 包内原生件在 arm64 的可用性。
4. 绕过 `build-standalone-server-artifact.mjs` 的 win32/x64 硬编码，直接产出可运行的 `bootstrap.js + bundle/ + node_modules` 目录。
5. 启动服务，跑冒烟：`GET /mobile/` 200、`GET /api/mobile/bootstrap` 返回结构、创建一次会话、发一条消息。

验收：
- [x] arm64 容器/真机上服务启动无未捕获异常
- [x] `/mobile/` 返回完整 HTML（含 manifest 与 assets）
- [x] 能完成一次消息往返（模型可走任意 provider）
- [x] 记录实际内存占用与冷启动时间

progress（2026-12-19 更新）：x86_64 模拟器（雷电 9）与 arm64 真机（BRE-AL80）均已达成全部四项。x64 数据见 `docs/milestones/M0-x64.md`；arm64 见 `docs/milestones/M1-shell.md` 的 12-19 节。CI 目前只打 APK（rootfs 产物走 release asset），engine 构建脚本仍在 `_lab` 未入库。

载体：GitHub Actions `ubuntu-24.04` runner（公开仓库免费），产物为 APK artifact（见 `.github/workflows/build-apk.yml`）。本机无 Docker/WSL。

## M1 壳套 PWA（v0.1，能日常用）

目标：APK 装上，能打开、能聊天、能看文件。

做法（2026-12-19 实录，已按 ADR-0008 改为自建壳）：
1. 纯 Kotlin + GeckoView（143）壳，`GeckoRuntime` + `GeckoSession` 加载 `http://127.0.0.1:<port>/mobile/`。端口从 server 的 `ready: port=` 解析。
2. 自带 PRoot（Termux proot 动态链接版 + 自编 `libprootx.so` wrapper）+ arm64 rootfs（ubuntu-base 24.04 + Node 24.23 + hana-server 1.5.118-beta）。rootfs 打成 `rootfs.payload` 放 assets，首次启动解压到 files/runtime。
3. 前台服务 `HanaEngineService` 持引擎（START_STICKY、常驻通知）；`EngineHost` 共享 port/logs；MainActivity 只轮询它。
4. 权限：targetSdk 28（PRoot 的 ptrace 需要），`jniLibs.useLegacyPackaging=true`；Android 12 EMUI 首装要允许通知。

验收：
- [x] 首次安装后自动解压并启动引擎（解压→PRoot→server→`/mobile/` 自动；登录需人工设初始密码，全新安装的模型配置也需人工，留到新外壳）
- [x] 杀后台再回前台，连接自恢复（12-19 实测：force-stop 后重开 21.8 s `/mobile/` 200，前台服务重建；按 HOME 30 秒在线）
- [x] 息屏 30 分钟后仍在线（12-19 实测：Dozing 30 分钟 `/mobile/` 200；未加 Doze 白名单，充电中，未解锁）
- [x] 能收发消息、上传图片、查看 workbench 文件（收发消息 15:25 界面实测；上传图片与 workbench 12-19 16:40–17:00 实测通过，上传图片需壳里的文件选择器修复）

progress（2026-12-19）：第 1 条达成（除初始密码/模型配置）；第 2、3 条达成（16:00–16:31 实测，见 `M1-shell.md`）；第 4 条全部达成（15:25 界面真实对话 + 工具调用；16:40–17:00 工作台文件查看、上传图片）。已上云：组织 `hana-go`、两仓公开、CI 打 APK。真机：`hana-go-app` 跑通全链路，前台服务与硬链接修复完成；壳里补了 GeckoView `PromptDelegate.onFilePrompt` + content URI 转存（见 M1-shell 16:40 节）。已知缺口：bubblewrap 用不了（内核无 user namespaces）、node-pty 未编。

progress（2026-12-19 晚）：x86_64 虚拟机测试台（BlissOS 15.9.2 on VirtualBox，`127.0.0.1:5599`）搭起并跑通全链路：探针 `ptrace(TRACEME)` ok（雷电的 uid≥10000 拒绝在这里不存在）、x86_64 APK（466.6 MB）装 → PRoot → server → 初始化 UI → 会话 → 一轮对话。**初始化流程（ADR-0012）在 VM 的原生 Android-x86 环境首次跑通**（arm64 真机尚未实跑），顺带修了 `saveUtilityModels` 多传 `utility_large` 的 400。见 `milestones/M1-x64-vm.md`。

## M2 原生聊天（v0.2）

目标：用原生 Kotlin 界面重写会话列表、消息流、审批，卡片内嵌 WebView（ADR-0008 已放弃 Flutter 与 dsh-go 的 `dsh_client`）。技术规划与分步见 `docs/06-surfaces.md`（原生宿主 + Web 表面，ADR-0011）。

关键决策点：
- 新写 `hana_client` 对接 Hana 的会话/流式协议（原「是否保留 dsh_client」一问已随 ADR-0008 作废）
- 卡片渲染的 WebView 池化策略
- 流式输出的增量渲染与 Hana 的 SSE/WS 分片对齐

验收：
- [ ] 会话列表、消息、工具调用卡、审批全部原生渲染
- [ ] 长回复流式不掉帧（目标 60fps，滚动不重建整表）
- [ ] show_card 正确渲染并可交互

## M3 能力平权（v1.0）

- 终端、文件浏览、插件安装与配置
- Studio / workbench 的移动端形态
- Bridge 配置（微信 / QQ / Telegram / 飞书）
- 多 Agent 切换、记忆浏览

验收：
- [ ] 桌面端能做的事，手机端 80% 可完成（例外：Electron 专属面板、超宽布局）

## 里程碑节奏（不承诺日期）

M0 一周内出结论；M1 两到三周；M2 一个月量级；M3 以季度计。每个里程碑结束写一份 `docs/milestones/Mx.md`，记录实测数据与偏差。
