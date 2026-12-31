# 决策记录

格式：ADR 编号 / 状态 / 日期 / 结论 / 理由 / 代价。

## ADR-0001 项目命名：hana-go

- 状态：已定（2026-12-05）
- 结论：项目名 `hana-go`，取 kanako 谐音，也念「花子」，意为带着 Hana 去旅行。
- 理由：短、可念、有双关；与上游 `dsh-go` 形成同一命名家族，一眼看出是同类东西。
- 代价：`hana-go` 组织名在 GitHub 与 npm 均未被占用（2026-12-05 查），但通用词容易被抢注。

## ADR-0002 起点：fork dsh-go，换引擎不换箱

- 状态：已被 ADR-0008 取代（2026-12-05）
- 结论：fork 整个 dsh-go，保留运行时与原生层，替换引擎与前端协议。
- 理由：Android 上的 PRoot 引导、Node 分发、保活、更新、权限是全项目最脏且最容易翻车的部分，dsh-go 已经跑通并有 3.8 万星的真实设备覆盖。
- 代价：继承一个 Flutter 巨型代码库（ui 下 40 个目录、聊天 123 个文件），以及它的历史包袱与上游合并成本。

## ADR-0003 许可：整体 AGPL-3.0

- 状态：已定（2026-12-05）；fork 前提已被 ADR-0008 取消，AGPL 为自选而非义务
- 结论：App 侧衍生物按 AGPL-3.0 发布；Hana 的 Apache-2.0 代码单独保留声明与 NOTICE。
- 理由：AGPL 具有传染性，fork 后分发即触发源码开放义务。Hana 的 Apache-2.0 允许打包与再分发，需保留版权与修改说明。
- 代价：一旦公开分发，整套代码必须开源，无法转为闭源产品。自用与内测不受约束。
- 2026-12-19 备注：ADR-0008 改为自建壳、不 fork dsh-go，AGPL 传染的前提不再成立；App 仍自选 AGPL-3.0，Hana 的 Apache-2.0 声明与 NOTICE 义务照旧。

## ADR-0004 本地优先，暂不上云

- 状态：已定（2026-12-05）；「延后远端」部分已被 ADR-0010 取代
- 结论：先在本地工作区建立多仓库结构，GitHub 组织与远端推送延后。
- 理由：架构与可行性未验证前，远端只是噪音；名字与组织结构还会变。
- 代价：没有备份与异地协作；需在 M0 结束后尽快建远端并推送。

## ADR-0005 引擎与 App 分仓

- 状态：已定（2026-12-05）；`hana-go-engine` 于 2026-12-19 建仓（见备注）
- 结论：
  - `hana-go-core`：文档、决策、脚本、可行性实验
  - `hana-go-engine`：Hana server 的 arm64 构建、补丁、每日产物
  - `hana-go-app`：fork 自 dsh-go 的客户端
- 理由：引擎跟随 Hana 上游高频更新，App 跟随 dsh-go；两者发布节奏不同，分仓能独立打 tag、独立 CI。
- 代价：跨仓版本对齐需要显式的兼容矩阵文件。
- 2026-12-19 备注：`hana-go-app` 已按 ADR-0008 自建、不再是 fork。`hana-go-engine` 仓同日建仓（`hana-go/hana-go-engine`，首个提交 `c1826de`）：`scripts/build_rootfs.py`、`scripts/sanitize_payload.py`、`docs/pipeline.md`、`licenses/HanaAgent-LICENSE.txt`。CI `build-rootfs.yml` 随后补上（`307dec3`，`workflow_dispatch`，`ubuntu-24.04-arm`）：从 `liliMozi/openhanako` 源码（`main` 快照 `9a6cabf`）构建 full server 并打 rootfs，首跑 run `50504404506` 成功（约 2m15s，artifact 219.0 MB，version `0.450.0`）。**尚未在设备上回归，未替换 `hana-go-app` release 上的 1.5.118-beta payload；每日定时未启。**

## ADR-0006 前端分两段：先 PWA 后原生

- 状态：已定（2026-12-05）；整页渲染内核由 ADR-0008 定为 GeckoView，表面容器后由 ADR-0015 定为系统 WebView
- 结论：M1 用 WebView 套 `/mobile/`，M2 再重写原生聊天。
- 理由：先交付可用产品，再优化体验。PWA 已经是 Hana 官方维护的前端，免费跟随上游。
- 代价：M1 阶段 UI 是网页质感，手势与键盘行为不如原生。

## ADR-0007 本地优先，能展示的界面之前不动云

- 状态：已定（2026-12-05）；复议条件作废（见末尾）
- 结论：在出现一个能拿出来给人看的界面之前，不建 GitHub 组织、不建远端仓库、不写 CI、不把验证搬到云上。一切在本地工作区与雷电模拟器里完成。
- 理由：远端与 CI 只服务于分发和 arm64 验证，而 arm64 的前提是这个东西值得继续做。判断值不值得，最直接的证据是屏幕上能不能用。本地模拟器已经能跑完整引擎，把界面跑出来的成本远低于维护一条流水线。另外，没有界面的项目推上云只是把失败公开化。
- 代价：arm64 验证被推到界面之后。期间只能用雷电的 `arm64-v8a` 转译做「能否加载」的冒烟，不能出性能结论，也没有离线备份。
- 复议条件：界面能在模拟器里完成一次真实的聊天往返并截图。此时可以重新讨论远端与 CI。
- 后续：2026-12-19 由 ADR-0009 收紧，此条复议条件作废。

## ADR-0008 自建壳，自带渲染内核

- 状态：已定（2026-12-05）
- 结论：不 fork dsh-go 的 Flutter App。壳自己写，纯 Kotlin；渲染用 GeckoView（Mozilla 的 Firefox 内核，MPL-2.0），不依赖系统 WebView。dsh-go 只作为 runtime 资产参考（PRoot 启动参数、rootfs 构建思路、manifest 设计），不继承它的 UI 层。
- 理由：
  - 系统 WebView 的版本不在我们手里。实测雷电 9（Android 9）内置 WebView 是 Chrome 91，Hana 前端用了 `Object.hasOwn` 与 `findLast`，直接崩。用户设备上的 WebView 取决于厂商固件与是否装了 Play，无法假设。
  - Chromium 没有可嵌入的官方 AAR；Crosswalk 已死；CEF 面向桌面。GeckoView 是唯一成熟的开源可嵌入引擎，按 ABI 分包发布，x86_64 与 arm64 都有。
  - 纯 Kotlin 壳去掉 Flutter 这一层，体积更小、启动更快，也不需要维护 MethodChannel 协议。
- 依据：GeckoView 最新为 161（2026-11-30），单 ABI AAR 约 90 MB（x86_64 94 MB，arm64-v8a 89 MB），Mozilla 自 2025-09 起要求 Android 8.0（API 26）。这与 dsh-go 原有的 Android 8.0+ 下限正好对齐，不需要抬高 minSdk。
- 代价：
  - APK 每 ABI 多约 90 MB，叠加 rootfs 与 Hana 产物后预计 300 MB 上下。
  - GeckoView 常驻内存比系统 WebView 高，叠加 Hana server 的 364 MB，8 GB 机器可接受，4 GB 机器需要实测。
  - 放弃 dsh-go 的 Flutter UI 资产，M2 的原生界面要自己搭。
  - GeckoView 是 MPL-2.0，可再分发，但需保留声明与修改说明；与 App 侧的 AGPL-3.0 相容。
- 复议条件：真机上 GeckoView 的内存或滑动性能不可接受，或 APK 体积超过 400 MB 而无法拆分交付。
- 2026-12-19 备注：带 rootfs 的 x86_64 debug APK 548.7 MB（12-06 旧构建；12-19 VM 用的 x86_64 APK 466.6 MB；arm64 448.3 MB），已超 400 MB 线。拆开看：约 356 MB 是 rootfs，其余里有 84.6 MB 的 GeckoView AAR（debug 未裁剪）。暂不复议，等 release 裁剪后再算；M2 的表面内核由 ADR-0015 局部修订为系统 WebView。

## ADR-0009 工作规矩：独立运行前不托管，commit 前审查与隐私检查

- 状态：已定（2026-12-19），取代 ADR-0007 的复议条件；第 1 条的限制已于同日由 ADR-0010 解除
- 结论：三条硬规矩，详见 `docs/05-rules.md`。
  1. 在能拿出一个离开电脑独立运行的应用（断掉 PC 与 adb 后 App 自己拉起引擎并可用）之前，不建托管仓库、不推代码、不写 CI。
  2. 不随意 commit；每次 commit 前开一个子代理审查本次 diff 的代码健康性；推到托管时先合并多次 commit。
  3. 每次 commit 前跑一次全量隐私检查（凭据、个人信息、内网信息、日志与对话、rootfs 等打包产物）。
- 理由：M1-shell 在模拟器里能聊天之后，离「离开电脑也能用」还有 PRoot 进壳、前台服务、首次解压、动态端口几道关。在这之前把半成品推上云、随手提交、把带密钥的 rootfs 或本机路径送出去，都是给自己埋雷。规矩立在头里，比事后清理省心。
- 代价：托管带来的异地备份与 CI 继续缺位；每次 commit 多一道子代理审查与隐私检查的工序。

## ADR-0010 上云：判据达成，建组织与 CI

- 状态：已定（2026-12-19）
- 结论：
  - 05-rules 第一条的判据已达成：真机 BRE-AL80（Android 12，arm64）上 App 自行解压并拉起 PRoot + Hana server，手机界面里登录、对话、工具调用正常；拔线后同样可用（见 M1-shell 12-19 节与当日两张手机截图）。
  - 建 GitHub 组织 `hana-go`（公开仓库 `hana-go/hana-go-core`、`hana-go/hana-go-app`，默认分支 `main`）。两仓各一个干净初始提交；`LICENSE`（AGPL-3.0）已补。
  - CI：`hana-go-app/.github/workflows/build-apk.yml`（ubuntu-24.04 runner）：从 release `v0.1.0-m1` 的 asset 取 `rootfs-arm64.payload` → `gradlew :app:assembleDebug` → sha256 → artifact。rootfs 不进仓。
  - 05-rules 第一条的限制从此解除；第二、三条（子代理审查、隐私检查）继续有效。ADR-0004 中「延后远端」的部分被本条取代。
- 理由：判据达成；CI 用公开仓库免费 runner；产物走 release asset / artifact。
- 代价 / 遗留：CI 目前只打 APK；jniLibs 的构建脚本还在 `_lab`（未进仓库），rootfs 构建脚本已入 `hana-go-engine`（见 ADR-0005 备注）；全新安装的初始密码还没做成自助流程（已由 ADR-0012 的初始化流程接管，x86_64 VM 已跑通）。
- 2026-12-19 晚补：`hana-go-engine` 建仓（见 ADR-0005 备注）。

## ADR-0011 M2 架构：原生宿主 + Web 表面，卡片可换容器

- 状态：已定（2026-12-19）
- 结论：
  - M2 起，壳分两层：原生宿主层（Kotlin：会话列表、消息流、输入、审批、设置框架）+ Web 表面容器（WebView：show_card 卡片、插件 page/widget/设置 tab）。
  - 卡片的容器不止一种：InlineCard（时间线）、FullSurface（全屏）、FloatingCard（应用内浮窗）、OverlayCard（系统悬浮窗，先只做审批）、AppWidget（桌面小组件，可选）。内容与协议仍是服务器给的 `/api/cards/:id` 与插件 surface URL，不为浮窗单造协议。
  - 详细规划见 `docs/06-surfaces.md`。
- 理由：插件与卡片的 UI 是服务器产出的 HTML 表面（iframe + postMessage + 作用域 cookie），全用原生重画等于重写插件运行时并让插件作者改代码；整页 Web（M1）又保不住原生手势与手感。只重画宿主骨架，生态照旧。
- 代价：宿主要自己实现一份表面桥（卡片 resize/ping、插件 SDK 若干能力）；渲染内核与池化策略要实测；多容器带来更多生命周期分支。
- 复议条件：表面容器在真机上的性能或输入体验不可接受，或桥接成本失控。

## ADR-0012 初始化：前端接管，页面与状态归壳（对齐桌面端）

- 状态：已定（2026-12-19）；流程与资源来源已由 ADR-0016 修订（2026-12-26）
- 结论：
  - 首次启动流程（欢迎 → 外观 → 身份 → 接模型 → 等待）是壳里的原生 Compose 状态机（门禁在 `InitUi.kt` 的 `InitFlow` 内 + `InitPrefs` 存状态），页面、顺序、完成判定全在 `hana-go-app`。不拼网页 onboarding 页面，不走 `/api/web-auth` 密码登录。
  - 鉴权按桌面客户端同一模式：壳读 `/root/.hanako/server-info.json` 的 loopback token，REST 带 `Authorization: Bearer <token>`；卡片 WebView 需要的会话 cookie 用 `POST /api/web-auth/login {credential:<token>}` 换取（桌面端同一条路）。本地账户密码与 cookie 持久化从原生壳退役。
  - 首启判定 = 壳的旗标（`welcome_seen` / `setup_step` / `key_skipped`）+ 引擎事实（运行环境阶段与进度、`user/preferences.json` 的 `setupComplete`、有没有可用模型）。完成时 `POST /api/preferences/setup-complete` 并清 `setup_step`。
  - 与桌面端对齐的写入：身份 `PUT /api/agents/:id/config {user.name, agent.name, memory.enabled}`（顺带 `locale` 取设备语言）；模型 `POST /api/providers/test` → `POST /api/providers/fetch-models` → agent config 的 `api.provider`、`providers.<name>{base_url,api_key,api,models}`、`models.chat{id,provider}` → `PUT /api/preferences/models` 的 `utility`/`utility_large`。省略桌面端的独立 Locale、Workspace、Tutorial 页（locale 随身份写，工作区用引擎首启默认，无教程）。
  - 流程细节见 `docs/design/onboarding.md`。
- 理由：桌面端就是「前端客户端 + 本机引擎」的关系（桌面主进程把 server token 交给渲染进程，onboarding 是自家的六步向导，`setupComplete` 只是完成事实）；dsh-go 也把首启状态放在 App 自己手里。以网页 onboarding 的步骤和接口为骨架，会让壳被网页端牵着走，还多出密码这一层并不需要的门。
- 代价：状态有两处（壳的 SharedPreferences + 引擎 preferences.json），需按门禁规则明确优先级；卡片等 Web 表面要换一次 cookie；旧登录页/cookie 代码退役；外观页引入浅/深色切换。
- 状态注记（2026-12-19 晚）：`PUT /api/preferences/models` 的 `utility_large` 在 1.5.118-beta 已废弃（传了回 400，`shared model utility_large is no longer supported; set utility instead`），实现改为只发 `utility`（`HanaClient.saveUtilityModels`）。


## ADR-0013 x86_64 虚拟机测试台：VirtualBox + BlissOS 15.9.2

- 状态：已定（2026-12-19）
- 结论：
  - 日常 x86_64 验证用 VirtualBox 里的 BlissOS 15.9.2（Android 12L，SDK 32）常驻 VM（`_lab\vm`，`BlissOS15`，`adb connect 127.0.0.1:5599`），不再依赖真机 USB，也不再指望雷电 9（其内核对 uid≥10000 的进程拒绝 PTRACE_TRACEME，PRoot 起不来）。
  - arm64 真机（BRE-AL80）保留做发布前回归；VM 只当测试台，不替代真机。
  - 不用 Android SDK 的 AVD（要装 emulator 包 + AEHD 驱动，可能和雷电的虚拟化驱动打架）；不选 Android 9 级镜像（AOSP WebView 太老，Hana 前端会崩）。
  - VM 的冷启动走 `_lab\vm\boot_bliss.ps1`（GRUB 里给 PC-Mode 项行尾追加 ` nomodeset HWACCEL=0`；有效因子未拆解）或快照 `m1-x64-onboarded-20261219`；GRUB 持久化待做（guest 无 root）。
- 理由：雷电 9 的 ptrace 拒绝验证过的路径都绕不开；手机线极易掉；VM 可快照、可多开、WebView 是新 Chromium；实测 x86_64 上 PRoot 可用、全链路通。
- 代价：VMSVGA 下需要 GRUB 编辑（尚未持久化）；分辨率 1024×768 软件渲染、速度约 2 分钟起引擎；屏幕会休眠要唤醒；x86_64 构建切换目前要手改 `build.gradle.kts` 两行和换 payload。

## ADR-0014 版本号语义：语义化版本 + HanaAgent 内核版本后缀

- 状态：已定（2026-12-19）
- 结论：
  - 版本串格式：`<自己 x.y.z>-<代号>-<HanaAgent 适配版本>`；稳定版无代号时写 `<自己 x.y.z>-<HanaAgent 适配版本>`。
    - 例：`0.2.0-alpha-1.5.118-beta`（首个先行版）、`0.2.0-beta-1.5.118-beta`、`1.0.0-1.5.118-beta`、`1.0.1-1.5.118-beta`。
  - 自己 x.y.z：遵循语义化版本。major = 破坏性变更（数据/协议不兼容、必须迁移或重装）；minor = 新功能（新的可展示能力）；patch = 修复与小改。
  - 代号：`alpha`（早期先行，给少数人试）/ `beta`（对外测试）/ `rc`（候选）；稳定版不写代号。
  - HanaAgent 适配版本 = 本版随包/适配的 Hana server（内核）版本，照 `server-info.json` 的 `version` 原文写（如 `1.5.118-beta`，带它自己的后缀）。
  - Android `versionName` 就是这个字符串；`versionCode` 另用一个单调递增整数，与版本串分开维护，每次发布 +1。
  - Git tag = `v` + 版本串（如 `v0.2.0-alpha-1.5.118-beta`）；alpha/beta/rc 在 GitHub 上标 prerelease。
  - 旧版本 `v0.1.0-m1` 保留不动（旧命名，不追溯重命名）。
- 理由：单看 app 的 0.1/0.2 不知道它适配的是哪一版 Hana 引擎；引擎跟上游高频更新，把适配版本钉在版本串里，安装包、日志、issue 里一眼能对上。
- 代价：版本串变长；引擎升级后发新版要记得同步后缀（如引擎升到 1.6.x，app 即使无功能改动也要 patch 一位）。

## ADR-0015 表面容器用系统 WebView（局部修订 ADR-0008）

- 状态：已定（2026-12-19，S2 实施时落定，本文事后补记）
- 结论：M2 的 Web 表面（卡片 InlineCard / FullSurface，以后的插件表面）用系统 WebView + 壳自带宿主页（iframe + postMessage 桥）；整页 `/mobile/` 回退路径仍用 GeckoView。ADR-0008「渲染用 GeckoView」限定为整页级渲染。
- 理由：桌面端是 Electron（Chromium），系统 WebView 同内核，卡片与插件表面渲染更接近 1:1；S0 在真机 Android 12 WebView 114 上验过真卡片 + postMessage 桥全通；GeckoView 没有 `addJavascriptInterface`，桥要绕 WebExtension，成本高。
- 代价：表面内核版本回到「不可控」这条老风险（老设备 WebView 偏旧；插件页若是 Vite ESM 需较新 WebView，未验）；与整页 GeckoView 两套内核并存。
- 复议条件：表面在旧 WebView 上出现兼容问题，或两套内核的包体 / 内存不可接受。

## ADR-0016 初始化 v2：引擎联网下载，边配置边下

- 状态：已定方向（2026-12-26 手绘重画，待实现；修订 ADR-0012 的流程：页面顺序、资源来源、模型接入、权限、完成判据；「其他设备」一条已由 ADR-0017 取代（2026-12-31））
- 结论：
  - 引擎 rootfs 不再随普通 APK 内置，改为联网下载；另发一个内置 payload 的 offline APK（同一套代码，构建时带 assets，装了它直接走本地解压/安装，不需网络）。下载慢，所以确认后后台下载，边配置边下载，最后自动完成配置。
  - 流程改为：欢迎 → 模式选择（本地；官方云 / 其他设备为「敬请期待」，返回模式选择）→ 外观 → 资源下载确认 → 模型选择添加 → 添加 API key 并连接厂商 → 初始化助手和用户 / 导入助手 → 请求权限·手机特色能力 → 授权页（没勾则跳过）→ 资源等待（完成或未选择下载则跳过）→ 引擎 setup + start → 写配置 → 对话页。
  - 「确认」= 立刻后台下载；「稍后」= 不下载，走完设置直接进主界面（资源等待、引擎 setup + start 两页一并跳过）。主界面无引擎时是空态 + 「下载引擎」提示，点了之后下载 → 安装 → 启动 → 自动写入前面攒的配置（等待形态复用资源等待页）。
  - 壳自己做 provider 连接：「测试连接」「拉模型列表」由壳直连 provider（按 `ProviderPresets` 的 api 方言），不经过引擎；配置先存壳，引擎起来后自动写。
  - 「资源等待」页的「完成」= 下载 + 安装都完成。
  - 不做「模拟 DSH 登入 DeepSeek 账号」：dsh 的登录是它自己的 OAuth client（PKCE + 127.0.0.1 回调），且依赖本机 runtime；Hana server 的 provider 也不认这份凭据。只留 API Key。
  - 外观页保留（在模式选择之后、资源下载确认之前），加一个独立开关「启用雷霆大圆角 + 液态玻璃」（叠加在浅色/深色/跟随系统上，不是第三套主题）；控件模板随之改造（记 `02-roadmap.md` 待排期）。
  - 通知权限（前台服务 / 常驻通知需要）归在「请求权限·手机特色能力」页的能力清单里，引擎启动前要到手。
- 理由：APK 448 MB 里 356 MB 是 rootfs；联网取引擎能把安装包压下来，下载慢就让配置与下载并行；也留「先不下载、先进主界面」的口子。权限分「勾选」与「真申请」两页是 dsh-Go 的路子。
- 代价：引擎到「引擎 setup + start」页才起，前面几页的测试连接与配置写入全由壳暂存、引擎起来后统一写；壳里要多一份 provider 客户端（各 api 方言）；下载链路要加校验、续传、失败重试与 offline 包入口；主界面要新增「无引擎」空态；壳状态要扩（模式、下载确认、权限勾选、导入来源、引擎待装、液态玻璃开关）。
- 待定：`各项功能的模型` 写哪些槽位（目前 chat + utility）；通知权限在 targetSdk 28 下如何申请、门禁竞态（`engine_pending` 时跳过 v1 补判 / 壳写配置先于门禁）需实现前定；详见 `design/onboarding.md`「v2 重画」节。

## ADR-0017 其他设备接入：官方设备配对 + 设备密钥

- 状态：已定方向（2026-12-31，未实现；待排期，见 `02-roadmap.md` 待排期；局部修订 ADR-0016 的「其他设备」一条）
- 结论：模式选择页的「其他设备」从「敬请期待」改成真接入：手机不装本地引擎，作为客户端连到别的设备上的 HanaAgent。
  - 鉴权走官方的设备配对（device credential），不用 1.5.x 的局域网网页登录通道（openhanako 1.6.1-beta 已移除 PWA 与旧局域网网页登录）。
  - 服务端接口（openhanako 1.6.74，`server/routes/devices.ts`，都只允许 local owner 调）：`POST /api/devices/pairing-sessions` → `pairingSessionId` / `userCode` / `expiresAt`；`POST /api/devices/pairing-sessions/:id/approve` → `secret`（设备密钥）+ device + credential（默认 scope `chat`、`resources.read`、`files.read`、`files.write`）；`GET /api/devices`；`POST /api/devices/:deviceId/revoke`；`POST /api/devices/credentials/:credentialId/revoke`。
  - 网络模式 `loopback` / `lan` / `custom_remote`（`server-network.json`），默认监听端口 14500。
  - 手机侧流程：扫码（二维码内容 `{"url":"http://IP:端口","key":"<设备密钥>"}`，沿用第三方 HanaMobile 的约定）或手填地址 + 密钥 → `GET /api/agents` 验通 → 存配置 → 直接进主界面。跳过「资源下载确认 / 资源等待 / 引擎 setup + start」和「模型 / 身份」（那些配置在对面 server 上）。
  - 壳侧：`InitPrefs` 加 `appMode`（local / remote）、`remoteUrl`、`remoteKey`；`HanaClient` 的 baseUrl 与 token 从这两处取；remote 模式不启本地引擎。
  - 电脑端出码：在电脑上跑脚本（照 HanaMobile `tools/pair-phone.mjs` 思路：读 `server-info.json` 的 owner token → 建配对会话 → approve → 拿 secret → 出二维码），放 `hana-go-app/tools/`。
- 理由：本地引擎 356MB 的下载、解压、启动都压在手机上；接入外部设备零安装，直接用对面 PC 的算力、记忆与文件。上游 1.6.1-beta 已经砍掉旧局域网网页登录，新接入要落在设备凭证这套上。
- 代价：远端不可达的离线与重试要自己处理（本地引擎有前台服务保着）；卡片 / Web 表面的 `baseUrl` 与 cookie 也得跟着指远端；`access.ts` / `devices.ts` 里有一批 `local_only` 路由（`requireLocalOwner`，如 `GET /api/access/summary`、`PUT /api/access/network`）设备凭证调不了；`POST /api/confirm/:confirmId` 不是 local-only，但按 capability 判权（`sessions.write` / `settings.write`），默认设备 scope 里没有，需实测或加 scope。
- 待定：扫码用相机（加 ZXing 一类依赖）还是先只支持从相册选图；测试靶子（本机 Hana 1.6.74 需把 `server-network.json` 从 loopback 改 `lan` 并重启；或先拿 1.5.118 rootfs 验，其 `.hanako` 里同样有 `devices.json` / `device-credentials.json` / `pairing-sessions.json`，但接口是否一致未验）；「官方云」仍是敬请期待。
