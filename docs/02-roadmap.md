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

progress（2026-12-19 更新）：x86_64 模拟器（雷电 9）与 arm64 真机（BRE-AL80）均已达成全部四项。x64 数据见 `docs/milestones/M0-x64.md`；arm64 见 `docs/milestones/M1-shell.md` 的 12-19 节。CI 目前只打 APK（rootfs 产物走 release asset），engine 构建脚本已入 `hana-go-engine`（`scripts/build_rootfs.py`、`sanitize_payload.py`），CI `build-rootfs.yml` 已配（手动触发首跑绿；定时未启，产物待设备回归）。

载体：GitHub Actions `ubuntu-24.04` runner（公开仓库免费），产物为 APK artifact（见 `.github/workflows/build-apk.yml`）。本机无 Docker/WSL。

## M1 壳套 PWA（v0.1，能日常用）

目标：APK 装上，能打开、能聊天、能看文件。

做法（2026-12-19 实录，已按 ADR-0008 改为自建壳）：
1. 纯 Kotlin + GeckoView（143）壳，`GeckoRuntime` + `GeckoSession` 加载 `http://127.0.0.1:<port>/mobile/`。端口从 server 的 `ready: port=` 解析。
2. 自带 PRoot（Termux proot 动态链接版 + 自编 `libprootx.so` wrapper）+ arm64 rootfs（ubuntu-base 24.04 + Node 24.23 + hana-server 1.5.118-beta）。rootfs 打成 `rootfs.payload` 放 assets，首次启动解压到 files/runtime。
3. 前台服务 `HanaEngineService` 持引擎（START_STICKY、常驻通知）；`EngineHost` 共享 port/logs；MainActivity 只轮询它。
4. 权限：targetSdk 28（PRoot 的 ptrace 需要），`jniLibs.useLegacyPackaging=true`；Android 12 EMUI 首装要允许通知。

验收：
- [x] 首次安装后自动解压并启动引擎（解压→PRoot→server→`/mobile/` 自动；初始密码与模型配置原需人工，现由 ADR-0012 初始化流程接管——x86_64 VM 冷装已跑通，arm64 真机尚未复跑）
- [x] 杀后台再回前台，连接自恢复（12-19 实测：force-stop 后重开 21.8 s `/mobile/` 200，前台服务重建；按 HOME 30 秒在线）
- [x] 息屏 30 分钟后仍在线（12-19 实测：Dozing 30 分钟 `/mobile/` 200；未加 Doze 白名单，充电中，未解锁）
- [x] 能收发消息、上传图片、查看 workbench 文件（收发消息 15:25 界面实测；上传图片与 workbench 12-19 16:40–17:00 实测通过，上传图片需壳里的文件选择器修复）

progress（2026-12-19）：四条全部达成——第 1 条原缺的初始密码与模型配置已由 ADR-0012 初始化流程接管（x86_64 VM 冷装跑通，arm64 真机尚未复跑）；第 2、3 条 16:00–16:31 实测；第 4 条 15:25 界面真实对话与工具调用、16:40–17:00 工作台文件查看与上传图片（壳补了 GeckoView `PromptDelegate.onFilePrompt` + content URI 转存）。已上云：组织 `hana-go`、两仓公开、CI 打 APK。已知缺口：bubblewrap 用不了（内核无 user namespaces）、node-pty 未编。实测细节见 `milestones/M1-shell.md`。

progress（2026-12-19 晚）：x86_64 虚拟机测试台（BlissOS 15.9.2 on VirtualBox，`127.0.0.1:5599`）搭起并跑通全链路：ptrace ok（雷电的 uid≥10000 拒绝在这里不存在）、x86_64 APK（466.6 MB）→ PRoot → server → 初始化 UI → 会话 → 一轮对话；顺带修了 `saveUtilityModels` 多传 `utility_large` 的 400。见 `milestones/M1-x64-vm.md`。

## M2 原生聊天（v0.2）

目标：用原生 Kotlin 界面重写会话列表、消息流、审批，卡片内嵌 WebView（ADR-0008 已放弃 Flutter 与 dsh-go 的 `dsh_client`）。技术规划与分步见 `docs/06-surfaces.md`（原生宿主 + Web 表面，ADR-0011）。

关键决策点：
- 新写 `HanaClient`（`com.hanago.app.data`）对接 Hana 的会话/流式协议（REST + WS；已建成，原「是否保留 dsh_client」一问已随 ADR-0008 作废）
- 卡片渲染的 WebView 池化策略
- 流式输出的增量渲染与 Hana 的 WS 事件分片对齐（1.5.118 实测事件序见 `04-handoff.md`）
- 折叠屏适配（展开双栏 / 合上单栏 / 半折叠；排在 S3 池化之前，先补 configChanges 与 WebView 不重建，见 `06-surfaces.md`「待办：折叠屏适配」）
- 动效（2026-12-31 记）：按 `design/hana-style.md` §1（instant .1s / fast .15s / slow .25s，ease-out cubic-bezier(.16,1,.3,1)）与 §3 落实。现状只有 `HanaToggle` 的 250ms 过渡和聊天 `animateScrollToItem`，其余都是硬切。要补：① onboarding 每页进页 `fade-up 10px` 0.25s ease-out（`InitUi.kt` 里按 `step` 的 when 分支换页）；② 思考 / 工具折叠与消息入场（`ChatUi.kt`，`AnimatedVisibility` / `animateContentSize`）；③ 页面级切换（会话列表 ↔ 聊天页 `ChatUi.kt` 的 `if (cur == null)`、onboarding 各 step、主界面状态切换，用 `AnimatedContent` / `Crossfade` 之类的过渡）；三档 duration 提成常量放 `HanaUi.kt`。

progress（2026-12-19）：S1 原生消息流完成并真机验证（会话列表 / 聊天 / 流式 / 思考与工具折叠 / 输入）；剩余：审批条、断线重连、新建会话（原「密码登录无 sessions.create」的 403 结论随鉴权改 loopback token 作废，需重验）、附件上传。S2 卡片表面落地并真机半验（卡片外壳正确、内容区空白待定位，表面内核用系统 WebView，ADR-0015）。初始化流程（ADR-0012）已在 x86_64 VM 跑通。详见 `06-surfaces.md`「S2 实施记录」与 `04-handoff.md`。

progress（2026-12-20）：S2 内容区空白已定位并修复（Compose AndroidView 给 WebView 套 WRAP_CONTENT LayoutParams → Chromium 首帧视口高度 0 → html/body 的 100%/vh 焊死、overflow:hidden 把 iframe 裁掉；`HanaWebSurface` 显式 MATCH_PARENT）。x86_64 VM 复验：内嵌卡片与全屏 CardFullSurface 均正常渲染。真机 BRE-AL80 待复验。

progress（2026-12-31）：OPPO PEQM00 真机：初始化 v2 从零跑通；S2 卡片内容区空白复验通过（内嵌 + 全屏都出内容）；S1 审批条落地并验过同意/拒绝（S1 视为完成，断线重连真机未单独验）；新会话页（默认落地，照桌面）、抽屉式会话列表、越界规则（hana-style §7）落地。

progress（2027-01-01）：修系统切深浅色崩——`configChanges` 补 `smallestScreenSize|screenLayout|uiMode`（未加 `density`）；`GeckoRuntime` 收成进程级单例（Activity 重建不再二次 create）；系统栏颜色改为跟主题走。`testOfflineDebugUnitTest` 通过；同日 OPPO PEQM00 真机复验通过（跟随系统切 uimode 不崩、pid 不变，横竖屏旋转也不重建）。

progress（2027-01-01 动效）：按 `hana-style` §1/§3 落地——`HanaUi.kt` 新增 `HanaMotionInstant/Fast/Slow`（100/150/250ms）、`HanaEaseOut`、`hanaTween()`、`HanaFadeUp(key)`（alpha 0→1 + 10dp→0，.25s ease-out）；`HanaToggle` 改走 `hanaTween`。`InitUi.kt` 的 `InitFlow` 整页 `when` 包进 `HanaFadeUp(pageKey)`（换页 fade-up）。`ChatUi.kt`：根级 `AnimatedContent` 只管阶段切换（连接中/失败/主界面，fade 250/100ms）；设置浮层改用 `AnimatedVisibility` 叠在主界面之上，1/8 屏宽浅滑入 / 浅滑出 + 淡入淡出（250ms，对称；整页宽度位移太远会像硬切）；会话页 ↔ 新会话页 `AnimatedContent`（fade + 横向 1/16 滑入，进去从右、回退从左）；消息/live 条目 `animateItem`（淡入 250 + 位移 150）；思考过程与工具详情的展开/收起 `AnimatedVisibility`。单测与 online debug 打包通过；OPPO PEQM00 真机验过：设置浮层开合、新会话 ↔ 聊天页切换、带思考 + 工具 + 卡片的真实回复（工具块展开正常、卡片正常显示），全程无崩溃。**未真机验**：onboarding 进页 fade-up（未复跑初始化）、live→定稿条目交接的观感。初始化 → 主界面那一层根切换（`MainActivity.kt`）未加动画。

progress（2027-01-01 外观过渡）：深/浅色切换与雷霆大圆角 + 液态玻璃开关也上了 250ms 过渡——`HanaTheme.kt` 存「显示中的调色板 + 玻璃因子」两个 state，`HanaThemeAnimator()`（放在 `MainActivity.HanaRoot` 根部）在切换时逐帧 lerp（18 个颜色 + 卡片透明度/highlight 描边），首次组合直接落到目标不播动画；`HanaRadiusDp` 改成 `animateDpAsState`（3dp ↔ 16dp）；`HanaRoot` 在组合期读 `Bg / isDark`，让系统栏颜色跟着逐帧重设（之前只在 `themeMode` 变化那一下重设，过渡时会残留旧色）。真机：深↔浅、玻璃开↔关切换后颜色/圆角/描边/系统栏都落到目标、无崩溃，测试后恢复浅色 + 玻璃关。注：`MaterialTheme` 的 colorScheme 仍瞬切（主要颜色都走 HanaTheme token，影响小）；卡片 WebView 内部颜色不跟主题走。

progress（2027-01-01 引擎启动页）：换成桌面启动页 splash 的样式（图先不做）——`HanaUi.kt` 新增 `HanaSpinner`（accent-light 轨道 + accent 1/4 弧，1.2s 匀速转）与 `HanaSplashLines`（桌面 `splash.lines` 10 条随机文案，`{name}` 换助手名，每 3s 淡出 0.4s 换行再淡入）。`InitUi.kt` 的 `WaitingScreen`（等待 / 首次准备）与 `MainActivity.kt` 的 `EngineEmptyScreen`（INSTALLING / STARTING / READY）都换成：圆环 + 随机一行 + `HANAAGENT` 字标 + 小字状态（带百分数）；出错分支仍保留原来的标题 + 错误 + 重试 + 日志；助手名取 `pendingSetup.identity.agentName`，没有就 Hanako。真机（OPPO PEQM00）：启动时抓到新启动页（圆环在转、文案「风穿过那些旧对话」、正在启动引擎），无崩溃。

验收：
- [x] 会话列表、消息、工具调用卡、审批全部原生渲染（2026-12-31 真机；会话列表改抽屉式，默认落地为新会话页）
- [ ] 长回复流式不掉帧（目标 60fps，滚动不重建整表）
- [ ] show_card 正确渲染并可交互（渲染 12-31 真机复验通过；`state.set` 交互未验）
- [ ] 动效按 hana-style §1/§3：onboarding 进页 fade-up、折叠 / 入场、页面切换过渡
- [ ] 折叠屏适配：展开双栏 / 合上单栏 / 半折叠（先补 configChanges 与 WebView 不重建，见 `06-surfaces.md`「待办：折叠屏适配」）

## M3 能力平权（v1.0）

- 终端、文件浏览、插件安装与配置
- 代码工作区（code 命名空间会话）：表面圆角归零的同构开关（对应桌面 `[data-square-corners]`，见 `design/hana-style.md` 第 6 节）；**coding 模式强制要求启用 shell 能力**（`exec_command` / 终端可用且已授权），不满足就不让进。前置阻碍：手机容器里 bwrap 用不了，`exec_command` 现在报 `EXEC_COMMAND_EXIT_NONZERO`，得先解
- Studio / workbench 的移动端形态
- 右侧工作室（2027-01-01 定，归 M3）：桌面会话右侧那块（`rightWorkspace`，中文包叫「右侧工作室」），移动端**像左侧会话抽屉那样用右抽屉**（窄屏从右边拉出，同一套往返手势）。内容照桌面拆：两个 tab「对话文件 / 工作室」；区块 进程（todos）、子对话、子助手、Workflow、本次对话（模型 / 授权目录）；面板菜单 浏览器 / 预览 / 后台任务 / 终端 / 工作区 / 改动；「笺」收起展开。归属：「对话文件、进程」数据现成（`GET /api/sessions/messages` 带 `sessionFiles`、`todos`），可以早做；浏览器 / 预览复用 FullSurface；终端 / 工作区 / 改动 / 后台任务要等 shell 沙盒那件事有解（bwrap 已判死路）；子对话 / 子助手 / Workflow 依赖多 Agent 能力（M3 现列「多 Agent 切换、记忆浏览」，这几个未单列，排期待定）；模型 / 授权目录与设置页重叠。详见 `06-surfaces.md`「待办：右侧工作室」。
- Bridge 配置（微信 / QQ / Telegram / 飞书）
- 多 Agent 切换、记忆浏览

验收：
- [ ] 桌面端能做的事，手机端 80% 可完成（例外：Electron 专属面板、超宽布局）

## 待排期（2026-12-26 记，方向已定，未排进 M 序号）

- **更新机制**（2027-01-01 起议，三层分开：壳 APK / 引擎 rootfs / 应用插件）：源顺序 Gitee → GitHub → eventuath（与引擎首次下载的源顺序不同，统一与否待定）；壳 APK 走系统安装器确认（不做静默自更新；固定签名 2027-01-01 已落地）；顺序：关于页先显示引擎版本 → 壳更新 → 引擎更新（关于页引擎版本 2027-01-01 已做，见 update.md「进度」）。见 `design/update.md`。
- **设置页**（2027-01-01 起议；第一版已落地并真机验过壳侧页面）：分页式（列表 → 点条目进详情），宽屏上侧边导航（左导航 + 右详情），折叠屏展开/合上切换保留选中条目；搜索框（条目级）。已做：外观 / 模型与服务商 / 引擎 / 权限 / 关于 + schema 型应用设置通用表单。未做：`app-ui` / `native` 型贡献、「我与助手」组。见 `design/settings.md`。
- **初始化 v2**（见 `design/onboarding.md`「v2 重画」、ADR-0016）：引擎改联网下载 + 另发一个内置 payload 的 offline APK；模式选择页（官方云 / 其他设备敬请期待，返回）；资源下载确认 / 等待 / 引擎 setup + start；只留 API Key（去掉 DSH 账号登录）；权限勾选 + 授权两页（通知权限归在能力清单）；边配置边下载、最后统一写配置。其中新件：① 壳侧 provider 客户端（测试连接、拉模型列表，按 `ProviderPresets` 的 api 方言直连）；② 主界面「无引擎」空态 + 「下载引擎」提示（点「稍后」走的路径，下载完成后自动写入攒下的配置）。（其中「其他设备敬请期待」已由 ADR-0017 推翻，见下条）
- **外观「雷霆大圆角 + 液态玻璃」**：外观页（模式选择之后、资源下载确认之前）的独立开关，叠加在浅色/深色/跟随系统上（不是第三套主题）；需要第二套 token（大圆角半径、玻璃材质的半透明底 / 高光描边 / 投影）并改造控件模板：`HanaTheme.kt`（颜色调色板）、`HanaUi.kt`（`HanaRadius` 与按钮/输入框/开关等组件）、`InitUi.kt`（服务商下拉、模型列表这些 onboarding 组件）、`ChatUi.kt`（气泡/输入区的硬编码圆角）、`SurfaceUi.kt`（卡片壳）；`design/hana-style.md` 第 4 节补玻璃材质取值。注意 minSdk 26 / targetSdk 28：Compose `Modifier.blur` 与 `RenderEffect` 真模糊只在 API 31+，低版本降级为半透明 + 描边，不做真模糊。
- **其他设备接入**（2026-12-31 记，ADR-0017）：模式选择页的「其他设备」从「敬请期待」改成真接入——官方设备配对拿设备密钥、扫码/手填地址，跳过本地引擎与引擎相关页；壳加 `appMode` / `remoteUrl` / `remoteKey`。

## 里程碑节奏（不承诺日期）

M0 一周内出结论；M1 两到三周；M2 一个月量级；M3 以季度计。每个里程碑结束写一份 `docs/milestones/Mx.md`，记录实测数据与偏差。
