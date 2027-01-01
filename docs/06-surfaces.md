# 技术规划：原生宿主与 Web 表面（M2 起）

状态：规划 + 实施记录（2026-12-19），与 ADR-0011 配套。
范围：M2 原生聊天、M3 能力平权。M1 的整页 GeckoView（套 `/mobile/`）不在本文内，保留作回退。

## 一句话

原生宿主（Kotlin）画框架，Web 表面（WebView）装内容。同一张卡片可以换容器：时间线里内嵌、点开全屏、应用内浮窗、系统悬浮窗、桌面小组件。表面协议不变（服务器给的 URL + iframe/postMessage），变的是壳把 URL 装进哪个容器。

## 为什么这样切

Hana 生态里有交互能力的部件，都是服务器产出的 HTML 表面。已从上游源码核实（`liliMozi/openhanako`，2026-12-19 主分支）。注：下节卡片机制按 main 分支源码写；1.5.118-beta 实测有差异，见「卡片」末尾的实测差异条。

- **卡片**（`server/routes/cards.ts`、`server/cards/card-document.ts`）
  - `PUT /api/cards/:cardId` 注册 `{ code, varsCss }`，内存 LRU，上限 256 张；`GET /api/cards/:cardId` 返回整页 HTML（reset + 排版 + 字体 + 渲染器采集的 CSS 变量 + agent 的 HTML/SVG 片段）。
  - 响应头 CSP：`sandbox allow-scripts`、内联脚本可跑、`connect-src 'none'`（卡片不能自己联网，只能给宿主发消息）。
  - 高度上报：卡片脚本 `window.parent.postMessage({ type: 'hana.card-resize', height }, '*')`；宿主可发 `hana.card-ping` 索取。
  - 卡片代码持久化在会话 JSONL 的 `toolResult.details.code`；渲染器每次挂载都先 PUT 再 GET，所以 server 重启后 LRU 空着也没关系。
  - **卡片状态活在 DOM 里**，没有服务端状态。重挂载 = 重跑 code 回到初始态；这一点对池化很要命，见下文。
  - **实测差异（1.5.118-beta，2026-12-19 手机 adb 实测）**：卡片文档比 main 丰富——83 KB，含 4 段 `data-hana-host-script`（`card-action-bridge`、`net-violation-reporter`、`resource-placeholder`、`resize-bridge`）；CSP 放行卡片自己的 base URL（`/api/cards/<id>/` 出现在 `script-src` / `style-src` / `img-src` / `connect-src` 等）；`hana.card-resize` 带 `{ height, width }`；还有 `card:sizing-mode(-request)`、`hana.card-action(-result)`、`hana.card-state-snapshot(-request)`、`card:request/response`、旧名 `hana.card-host-response` 等消息名。宿主实现以 1.5.118 实际下发的 HTML 为准（样本 `_lab/probe_card.html`，笔记 `_lab/s0_notes.md`）。
- **插件表面**（`PLUGIN_SDK.md` 的 UI Path、`core/plugin-surface-session-service.ts`）
  - 宿主发带 ticket 的 iframe URL；HttpOnly cookie 只作用于 `/api/plugins/{id}/assets/`。
  - 页面里用 `@hana/plugin-sdk` 的 postMessage 桥：`hana.ready()`、`hana.ui.resize()`、`hana.toast.show()`、`hana.resources.open()`、`hana.resources.pick()`、`hana.resources.requestAccess()`、`hana.api.fetch()`、`hana.assets.url()` 等。
  - 插件 page、plugin widget、设置里的插件 tab 走的都是这一套。

两条反面：全用 Kotlin 重画 = 重写一个插件运行时，插件作者还得改代码，上游一升级就要追一遍；全留整页 Web（M1） = 列表、输入、手势、键盘永远是网页手感，一处崩全挂。

所以只重画宿主的骨架：会话列表、消息流（文本 / 流式 / 思考折叠 / 工具折叠）、输入区、审批、设置框架。有交互、有文档的部件继续走 Web 表面。

## 分层

```text
Kotlin 宿主层
  ├─ 会话列表 / 消息流 / 输入 / 审批 / 设置框架   Jetpack Compose（选型见「8. UI 框架选型」）
  ├─ SurfaceHost        表面注册、URL 签发、桥接脚本管理
  ├─ WebSurface         WebView 容器：加载、生命周期、JS bridge、尺寸回调
  └─ WindowHost         时间线内嵌 / 全屏 / 应用内浮窗 / 系统悬浮窗 / 桌面小组件

Hana server（1.5.118-beta 起，已具备）
  ├─ /api/cards/:id     卡片 HTML（先 PUT 注册）
  ├─ /api/plugins/...   插件表面 URL + assets
  └─ /api/...  /ws     会话、消息、审批、流式
```

## 表面容器一览

| 容器 | 载体 | 需要的权限 | 首选用途 | 阶段 |
| --- | --- | --- | --- | --- |
| InlineCard | 时间线里的 WebView | 无 | show_card 卡片 | S2 / S3 |
| FullSurface | 全屏（或全屏 sheet）WebView | 无 | 大卡片、插件 page、设置里的插件 tab | S2 |
| FloatingCard | 应用内浮窗，可拖、贴边成气泡 | 无 | 要一直盯着的卡片（清单、计时） | S4 |
| OverlayCard | 系统悬浮窗 `TYPE_APPLICATION_OVERLAY` | `SYSTEM_ALERT_WINDOW`（华为：显示在其他应用上层） | 只做审批；原生小窗，不走 WebView（例外） | S5 |
| AppWidget | 桌面小组件（RemoteViews / Glance） | 无 | 静态降级：列卡片入口或静态内容，不跑卡片 HTML | S6 可选 |

容器是壳的事：同一个 `/api/cards/:id` URL，塞进 InlineCard 是对话里的卡片，塞进 FloatingCard 就是浮窗，点开是 FullSurface。OverlayCard 用原生小 View，AppWidget 只能静态降级，这两类是 WebView 之外的例外。不为浮窗单造协议。

## 技术要点

### 1. 渲染内核

已定：表面用系统 WebView（ADR-0015，S2 实施记录）。桌面端是 Electron（Chromium），系统 WebView 同内核，卡片渲染 1:1；S0 在真机 WebView 114 上验过真卡片 + postMessage 桥；GeckoView 没有 `addJavascriptInterface`，桥要绕 WebExtension，成本高。整页 `/mobile/` 回退路径仍用 GeckoView（ADR-0008）。两者内存同量级，实测见「S0 实测」。老设备 WebView 版本不可控这条风险仍在：卡片页是纯内联 HTML/SVG、ES5 级脚本，大概率能跑；插件页可能是 Vite 构建产物（ES module、`modulepreload`），旧 WebView 会崩（未验）。

### 2. 桥接（宿主侧）

- 卡片：按 1.5.118 实测消息集处理（`hana.card-resize`、`card:sizing-mode(-request)`、`card:request/response` 等，清单见附二；main 分支只有 `hana.card-resize` 加 `hana.card-ping`）。
- 插件 SDK：按 desktop 的宿主实现补能力清单，来源 `desktop/src/react/plugin-ui/plugin-ui-host-controller.ts`、`desktop/src/react/hooks/use-plugin-iframe.ts`、`PluginPageView.tsx`、`PluginWidgetView.tsx`。S0 把清单抄进本文附表。
- 实现方式：表面页面在 WebView 里由宿主注入一段 shim（监听 `message`、整理后转发给原生），或直接包一层宿主 iframe（复刻桌面「父页面 + iframe」的拓扑，`window.parent` 语义一致）。

### 3. 池化与状态

- 单表面内存约 170–205 MB（GeckoView 1 会话 170 MB，系统 WebView 1 页 ~205 MB，见「S0 实测」）。同时存活的表面要设上限（S3 定数），不可见的不销毁只离屏还不够，得看内存。
- **有状态的卡片不能随便回收**：卡片状态只在 DOM。滚出视口的卡片一旦销毁，用户勾的清单、填的字就没了。策略（S3 定）：时间线里只回收「无交互」的卡片（纯展示、Agent 生成的静态图/文案），或回收前把表单状态快照下来；滑出即让位给新实例。
- 插件表面同理。

### 4. 认证与 cookie

- 表面 WebView 走 `/api/...`，需要会话 cookie（HttpOnly SameSite=Strict）。壳用 `POST /api/web-auth/login {credential: <loopback token>}` 换 `hana_session`（ADR-0012），同步进系统 WebView 的 CookieManager。没有登录页。
- cookie 是 `127.0.0.1` 的，动态端口每次启动不同，host 保持一致即可（cookie 不分端口）。
- 不把 server token 暴露给任何页面；token 只在宿主侧调 API 用。

### 5. 安全

- 表面只加载 `http://127.0.0.1:<port>` 的 URL，不放通外网与 `file://`。
- JS bridge 只对表面页面注入，不全局开 `addJavascriptInterface` 通杀。
- 卡片自带 CSP 沙箱，不改；插件表面沿用它的 ticket + 作用域 cookie 机制。

### 6. 浮窗专有

- **应用内浮窗**：单 Activity 架构下把浮窗 View 加到 Activity 根布局之上；拖动、贴边、点击缩成气泡；返回键或点击展开回全屏；跨会话常驻（跨会话 = 在 App 内切换会话不消失）。
- **系统悬浮窗**：`SYSTEM_ALERT_WINDOW` 走 `ACTION_MANAGE_OVERLAY_PERMISSION` 让用户授权（华为另有一层开关）；窗口随前台服务活着。**只做审批**，用原生小 View（标题 + 摘要 + 批准 / 拒绝），不塞 WebView：系统悬浮窗的输入法焦点不可靠，而审批刚好不需要打字。点「展开」跳回 App 对应会话。
- 悬浮窗不能盖锁屏、状态栏与系统手势区；Android 12 起，系统会拦截从悬浮窗透传出去的触摸（untrusted touch），悬浮窗只能接自己的点击。

### 7. 桌面小组件（S6，可选）

RemoteViews/Glance 只支持有限的布局与点击，不能跑卡片 HTML。要做只能是「把卡片内容降级成静态视图」或者列出「今日卡片」跳到 App。先不急。

### 8. UI 框架选型（2026-12-19 定：Jetpack Compose）

实测工程 `_lab/composecheck`（不入库），用现有工具链（AGP 8.7.3、Kotlin 2.4.21、compileSdk 35、minSdk 26、targetSdk 28）加 `org.jetbrains.kotlin.plugin.compose` 2.4.21 + `androidx.compose:compose-bom:2026.06.01` + `androidx.activity:activity-compose:1.10.1`：能编过（首编 2m57s 含下载，增量 2.7s），装到真机渲染正常，`AndroidView` 嵌原生 View 互操作正常（截图 `_lab/composecheck_phone.png`）。

- **版本天花板（逐版读 AAR 的 aar-metadata 实测）**：Compose ui 1.12+ / material3 1.5 要 compileSdk 37 + AGP 9.1；ui 1.11.4 + material3 1.4.0（都 minCompileSdk 35、minAGP 8.6）是 compileSdk 35 能用的最后一档，对应 BOM 2026.06.01。activity-compose 1.10.1 是上限，1.11+ 要 compileSdk 36 + AGP 8.9.1。这组版本先钉死；要升就得 compileSdk 37 + AGP 9.1 一起升（CI 也要装 SDK 36/37）。
- **代价**：空 Compose HelloWorld 的 debug APK 11.4 MB（未压缩 dex 28 MB），对 448 MB 的壳约 +2.5%；没开 R8。依赖面多一批 androidx（lifecycle、activity、collection），`useAndroidX` 已开。
- **理由**：S1 要画的是流式消息流、思考折叠、工具折叠、输入框、审批条，全是 state→UI；Compose 用 `LazyColumn(key=)` + `animateContentSize`/`AnimatedVisibility` + `imePadding()` 直接写，View 体系要 RecyclerView + DiffUtil 手写流式追加与折叠动画。壳仍是单 Activity，S4 应用内浮窗在同一组合树；S5 系统悬浮窗是独立窗口（用 ComposeView 写原生小 View）。
- **未验**：真机 debug（无 R8）下 Compose 滚动/重排帧率未压测；不行先试 release 构建。

## 分步实施

- **S0 勘察与试验**：bridge 能力清单已入附录；手机实测 `POST /api/web-auth/login` → `PUT/GET /api/cards/:id` 已通过（1.5.118 结果见「实测差异」）。四段 host script 已通读（2026-12-19，见附二）。三项真机内核试验已做（见「S0 实测」）——**S0 完成，可进 S1**。
- **S1 原生骨架**：会话列表、会话数据（REST + WS）、消息流（文本 / 流式 / 思考折叠 / 工具折叠）、输入框、审批条（原生，Jetpack Compose，版本见「8. UI 框架选型」）。验收：用原生界面完成一轮带工具调用的对话。
- **S2 表面容器 v1**：`SurfaceHost` + `WebSurface`；时间线里 show_card 渲染为 InlineCard（先 PUT 再 GET，处理 1.5.118 实测消息集，见「实测差异」）；点开为 FullSurface；插件 page / widget / 设置 tab 走同一容器，桥接最小集（ready / ui.resize / toast.show / resources.open / api.fetch）。验收：`show_card` 可交互；插件 tab 能用。
- **S3 池化与生命周期**：表面复用、并发上限、有状态卡片的保活策略；滚动不重建整表。验收：长会话滚动不卡，CPU/内存可接受。
- **S4 应用内浮窗**：FloatingCard 容器（拖动、贴边气泡、展开回全屏）。
- **S5 系统悬浮窗**：审批卡（原生小窗 + 展开）。
- **S6 桌面小组件**：可选。
- M3 的终端、文件、插件安装、Bridge 配置等，沿用「原生宿主 + 表面」原则。

## 验收（M2 原有 + 新增）

- [ ] 会话列表、消息、工具调用卡、审批全部原生渲染
- [ ] 长回复流式不掉帧（目标 60fps，滚动不重建整表）
- [ ] show_card 正确渲染并可交互（InlineCard 走 `/api/cards/:id`）
- [ ] 插件 page / widget / 设置 tab 在表面容器里可用，插件无需改动
- [ ] 应用内浮窗：卡片可拖、可贴边成气泡、可回全屏
- [ ] 系统悬浮窗审批：来审批时浮出，批准 / 拒绝后回写并消失

## 待验证 / 风险

- 渲染内核：已定系统 WebView（ADR-0015）；旧设备 WebView 版本与插件页 ESM 兼容未验。内存数据见「S0 实测」。
- 卡片状态只在 DOM：回收即丢；池化策略是 S3 的硬骨头。（附二：1.5.118 有 `hana.card-state-snapshot(-request)` 拿本地层状态，可作为克隆/回收前快照的抓手。）
- 插件 SDK 桥的能力清单已核（见附录）；剩宿主侧实现与真机实测。
- 系统悬浮窗权限、EMUI 白名单、输入法焦点。
- 内存：S0 实测（见下）——GeckoView 1 会话 170 MB（含固定底座 ~130 MB），5 会话 250 MB；系统 WebView 1 页 app 83 + sandbox 122 ≈ 205 MB。表面上限数（S3）到时按这个再定。
- 卡片 GET 在 LRU 空时 404：渲染前必须先 PUT（桌面渲染器也是这么做的）。

## S0 实测：三项真机内核试验（2026-12-19 17:12–17:18）

探针 app `_lab/surfprobe`（com.hanago.surfprobe，Java，GeckoView 143 arm64 + 系统 WebView），设备 BRE-AL80 / Android 12。数据来自 logcat tag=surfprobe 与 `dumpsys meminfo`；Web 侧日志存 `_lab/surfprobe_web_log.txt`。

### 1. GeckoView 多 Session 内存

同一 `GeckoRuntime`，每个 Session 一个 420×160 的 GeckoView，各加载一张 `data:text/html` 小页；PSS 用 `ActivityManager.getProcessMemoryInfo` 对包名下全部进程求和。

- runtime 创建前：30 MB
- 1 Session：170 MB（主 30、:tab 34、:crashhelper 33、:gpu 71）
- 3 Session：247–250 MB（主 30、:tab 35 + 81–84、:crashhelper 33、:gpu 66–67）
- 5 Session：250 MB（与 3 Session 几乎相同；第 4、5 会话没再开新内容进程）

观察：GeckoView 143 默认不是每会话一个内容进程（5 个 Session 只看到 2 个 `:tab*` 进程，同源 data 页共享），增量到 3 Session 约 +40 MB/会话封顶。`:crashhelper` 33 MB 与 `:gpu` ~67 MB 是固定底座。基线 170 MB，5 个表面 250 MB。

### 2. 系统 WebView 带 cookie 打 127.0.0.1 动态端口

- UA：`Mozilla/5.0 (Linux; Android 12; BRE-AL80 …; wv) … Chrome/114.0.5735.196 Mobile Safari/537.36`。
- JS 能力：`Object.hasOwn`、`[].findLast`、`[].at`、`''.replaceAll`、`structuredClone`、`ResizeObserver` 全是 function；`document.cookie.length = 0`（hana_session 是 HttpOnly，符合预期）。
- 流程：HttpURLConnection `POST /api/web-auth/login`（手机容器的 Local User 测试口令，即 M1-shell 里那个）→ 200，Set-Cookie 两个（hana_session、hana_device）；`CookieManager.setCookie("http://127.0.0.1:20143/", …)` 后 WebView 加载 `/api/cards/probe_surf_1` 成功（见第 3 条）。
- 内存：WebView 渲染在 `com.huawei.webview:sandboxed_process0:…`（webview_zygote 的子进程，**不进 `dumpsys meminfo <包名>`**，要按 pid 查）。app 进程 83 MB + sandbox 进程 122 MB ≈ 205 MB（先开过 `/mobile/` 再换 host 页）。与 GeckoView 同量级。

### 3. 加载一张真卡片（WebView host 页 + iframe）

- `PUT /api/cards/probe_surf_1` → 200（contractVersion 1.0，sourceVersion sha256）；`GET /api/cards/probe_surf_1` → 200，77,468 B（代码片段比 `probe_20261219` 那份 83,913 B 短，所以小），含 card-action-bridge。
- 宿主页用 `loadDataWithBaseURL(BASE + "/")` 写一段 HTML：监听 `message`，`<iframe src=/api/cards/probe_surf_1>`。回来的消息依次是：`card:sizing-mode-request` → （答 `card:sizing-mode` mode=content）→ `card:request` state.get → （答 `card:response` ok）→ `hana.card-resize` `{height:256,width:0}` → （宿主改 iframe 高 256px）→ 宿主发 `hana.card-action` describe_elements 得 `hana.card-action-result`（interactiveElementsStatus=available，button 带 dataAttributes.invoke=b1、elementId=el_1）→ 宿主发 `hana.card-state-snapshot-request` 得 `hana.card-state-snapshot` `{state:{}}`。
- 小坑：首次 resize 报的 `width` 是 0（iframe 初始布局未定），宿主不能拿它当有效宽度。

结论：WebView 114 能把真卡片和 message 桥跑通；GeckoView 与系统 WebView 内存同量级（1 页均 ~170–205 MB，Gecko 5 表面 ~250 MB）。当时倾向统一 GeckoView，S2 实施时改为表面用系统 WebView（ADR-0015）。

## 附：S0 核实的桥协议（2026-12-19，读 `desktop/src/react/plugin-ui/` 与 `packages/plugin-sdk`）

### 封包

`@hana/plugin-protocol`：`{ protocol: 'hana.plugin.ui', version: 1, id?, kind: 'request' | 'response' | 'error' | 'event', type, payload?, error? }`。`hana.ready` / `ui.resize` 是 event；能力调用是 request / response（带 id，客户端默认 10 秒超时）。另兼容无 protocol 字段的老消息：`ready`、`navigate-tab`、`resize-request`。

### 插件 → 宿主

- event：`hana.ready`；`ui.resize`（{ width, height }）
- request：`toast.show`（{ message, type, duration }）、`external.open`（{ url }）、`clipboard.writeText`（{ text }）、`resource.open`（{ resource, mode }）、`resource.pick`（{ mode, multiple, capability? }）、`resource.requestAccess`（{ capability, resource?, reason? }）

### 宿主 → 插件

- event：`hana.theme.changed`（{ theme, cssUrl }）
- 各 request 的 response / error（code：`UNKNOWN_TYPE` / `SLOT_DENIED` / `CAPABILITY_DENIED` / `BAD_MESSAGE` / `HOST_ERROR` / `UNSUPPORTED_VERSION`；超时是客户端侧的 `TIMEOUT`）

### 槽位与授权（桌面默认值）

| 能力 | 允许槽位 | 要授权 |
| --- | --- | --- |
| toast.show | page / widget / card / settings | 否 |
| external.open | page / widget / settings | 是 |
| clipboard.writeText | page / widget / settings | 是 |
| resource.open / pick / requestAccess | page / widget / card / settings | 是 |

尺寸：卡片宽 50–400、高 30–600；表面（page / widget / settings）最小高 100，最大 = 视口高 − 48。

### 客户端 SDK（`packages/plugin-sdk`）

`hana.ready()`、`hana.ui.resize()`、`hana.theme.getSnapshot()/subscribe()`、`hana.toast.show()`、`hana.external.open()`、`hana.clipboard.writeText()`、`hana.resources.open()/pick()/requestAccess()`、`hana.api.url()/fetch()`、`hana.assets.url()`、`hana.host.request()`。

iframe URL 查询参数：`hana-host-origin`、`hana-theme`、`hana-css`、`pluginSurfaceSession`；`hana.api.fetch` 自动带 `X-Hana-Plugin-Surface-Session` 头。

### 对宿主的含义

- 插件页假设自己在 iframe 里：`window.parent` 是宿主页面，消息发给 parent。在 WebView 里直接当顶层页加载会 `parent === window`，桥不通。做法：WebView 加载壳自带的宿主页，里面 iframe 指向 server 给的 surface URL；宿主页监听 message、实现上表能力并转给原生。
- 卡片页走另一条：`hana.card-resize`（1.5.118 带 height 与 width）加上 `card-action-bridge` 那一串消息（见正文「实测差异」），不走上面的 SDK 封包。
- S0 已完成：四段 host script 已通读（附二）；三项真机实测已做（见「S0 实测」）。

## 附二：1.5.118-beta 卡片文档的四段宿主脚本（S0 通读，2026-12-19）

来源：`_lab/probe_card.html`（手机 1.5.118-beta 对 `PUT /api/cards/probe_20261219` 的响应，83.9 KB）。四段 `<script data-hana-host-script>` 由 server 组装进卡片文档：`card-action-bridge`（约 1500 行，主协议）、`net-violation-reporter`、`resource-placeholder`、`resize-bridge`。卡片侧只经 `window.parent.postMessage(..., '*')` 对外，用 `window.parent !== window` 判断是否在宿主里；宿主侧要在父页面监听 `message`。

### 消息（按方向）

卡片 → 宿主：

- `hana.card-resize` `{ type, height, width }`：load 后、ResizeObserver、`window.resize`、收到 `hana.card-ping` 后重报。height = `max(html.offsetHeight, body.top + max(body.offsetHeight, body.scrollHeight) + body.marginBottom)` 向上取整；width = `documentElement.clientWidth || innerWidth` 取整。同值不重发。
- `card:sizing-mode-request` `{ type }`（无 requestId）：卡片自我介绍性问候，重试间隔 100 / 300 / 1000 ms，收到答复即停。**宿主必须回 `card:sizing-mode` `{ type, mode }`**，`mode` ∈ `content`（聊天内嵌，高度随内容）| `viewport`（钉住/独立窗，高度随画框）；卡片把它写到 `html[data-card-sizing]`，卡片自己的全高 CSS 挂在 `[data-card-sizing="viewport"]` 下。
- `card:request` `{ type, requestId, capability, payload }`：能力请求（见下）。宿主回 `card:response` 或旧名 `hana.card-host-response` `{ type, requestId, ok, code?, error?, result? }`；`ok !== true` 一律按结构化失败处理（`code`/`error`/`result` 对象）。普通能力超时 5 s；`tool.invoke`、`net.request-access`、`link.open` 超时 6 分 10 秒。能力名别名：`invoke` → `tool.invoke`，`capabilities` → `host.capabilities`。
- `hana.card-action-result` `{ type, requestId, ok, result? | code?, error? }`：回答宿主的 `hana.card-action`。
- `hana.card-state-snapshot` `{ type, requestId, state }`：回答 `hana.card-state-snapshot-request`，只含本次加载以来 `state.set` 过的本地层（`localState`）。

宿主 → 卡片：

- `card:sizing-mode` `{ type, mode }`（见上）。
- `hana.card-action` `{ type, requestId, action, ... }`：`ui_action` 系的卡片内操作。action：`describe_elements`、`describe_dom`、`click_element{elementId}`、`click_sequence{steps|elementIds, intervalMs, actionRunId}`、`drag_element{elementId, targetElementId?, deltaX?, deltaY?, durationMs?}`、`scroll_element{elementId, scrollX, scrollY}`、`type_text{elementId, text}`、`press_key{keys, elementId?}`。返回 `describe_elements` 形状：`elements[]`（tagName / role / id / className / label / text / disabled / type / value / dataAttributes / bounds / operableCandidate / operabilityReasons / actions[] / elementId）加 count、truncated 等。宿主不做 agent 操作卡片时可以不应答。
- `hana.card-state-snapshot-request` `{ type, requestId }`：要卡片的本实例状态（拓到黑板/克隆前问）。
- `hana.card-data-changed` `{ type, data }`：推给卡片 `card.data.onChange` 的监听者。
- `hana.card-ping`（**裸字符串**，不是对象）：让卡片立刻重报一次 resize。
- `hana.card-keyboard-active` `{ type, active }`：宿主告知键盘占用状态。卡片在 `active !== true` 时拦截 keydown/keypress/keyup（`event.preventDefault` + stopImmediatePropagation），自己 pointerdown / touchstart 时视为激活，window blur 时释放。宿主若不发，卡片只认本地触摸。

### 能力（`card:request` 的 capability）

- `host.capabilities`：回 `{ ok:true, result:{ capabilities: { state, invoke, openLink, 'link.open', emit, … } } }`。每个能力可给状态字（`available` / `requires_host` / `local_fallback`）或 `{ status, … }`。
- `state.get` `{ key? }`：回 `{ ok:true, result:{ state, key?, value? } }`（无 key 给整份 state；有 key 给 value，缺失为 null）。
- `state.set` `{ key, value }` 或 `{ state:{…} }`：回 `{ ok:true, result:{ state } }`。脚本注释写明：**聊天卡的 state.set 由宿主本地确认、不落宿主存储（2026-08-20 定的）**，聊天卡的正式状态是卡片脚本里的 `localState` 层——宿主确认即可，别指望从宿主存储读回。
- `data.get`：回 `{ ok:true, result:{ data } }`；`data` 为空对象也算「有数据」，只有 `data` 为 null/缺失时卡片才回退到文档内嵌快照。
- `link.open` `{ url }`：只允许 http/https，回 `{ ok:true, result:{ opened, host, remembered } }`。卡片里的 http(s) 链接点击会被 bridge 拦下改走这里。
- `tool.invoke` `{ bindingId, input }`：调宿主工具绑定，超时最宽（6 分 10 秒）；卡片也可用 `data-invoke` 声明式触发同一路径（`window.card.invoke(bindingId, input)`）。
- `emit` `{ name, payload, to?, userGesture }`、`track` `{ name, payload }`：向外抛事件 / 埋点。
- `net.request-access` `{ host }`：CSP 拦了外域资源时，卡片（每 host 一次、最多 8 个）用这个请求宿主放行。宿主要么答 `ok:true` 并把 host 加进该卡的 CSP/代理，要么 `ok:false`。
- `run.status` / `run.cancel`：只有钉在黑板的卡才可用。
- 失败码举例：`CARD_HOST_CAPABILITY_REQUIRED`、`CARD_HOST_TIMEOUT`、`CARD_HOST_INVALID_RESPONSE`、`CARD_HOST_LINK_INVALID`、`CARD_HOST_LINK_SCHEME_REJECTED`、`CARD_HOST_STATE_KEY_REQUIRED`、`CARD_HOST_STATE_TOO_LARGE`、`CARD_HOST_TOOL_UNAVAILABLE`、`CARD_HOST_CAPABILITY_NOT_SUPPORTED`、`CARD_HOST_DATA_REQUIRES_HOST`。

### 另外两段（不需要宿主应答，只需知道）

- `net-violation-reporter`：监听 `securitypolicyviolation`，对 `img-src/media-src/font-src/style-src/script-src/connect-src` 拦截到的外域 host 走 `net.request-access`（同 host 去重、上限 8）。
- `resource-placeholder`：`img/video/audio/source` 加载失败（error 事件、`<picture>` 全部源失败）时，把该节点换成 `div[data-card-placeholder]`（图标 + alt + "This resource is no longer where it was"）。纯卡片侧。
- `resize-bridge`：见上 `hana.card-resize` / `hana.card-ping`；还会给有内部滚动器的文档设 `overscroll-behavior: contain`。

### 对宿主实现（S2 InlineCard / FullSurface）的含义

1. 拓扑：WebView 里加载壳自带的宿主页，里面 `<iframe src="/api/cards/<id>">`；父页监听 `message`，按 `requestId` 配对，回发用 `iframe.contentWindow.postMessage(...)`。卡片所有出站都用 `'*'`，不验 origin，宿主侧也无从靠 origin 区分，靠「收到的消息来自自己 iframe」控制。
2. 最小应答集（InlineCard）：`card:sizing-mode`（→ `content`）、`state.get`/`state.set`（本地确认，内存里按卡片实例存）、`data.get`、`host.capabilities`、`link.open`、`click` 外链的 `net.request-access`（可先一律拒）。收到 `hana.card-resize` 改 iframe 高度。`hana.card-state-snapshot-request` 在要把卡拓出/克隆时发。
3. 宿主发 `hana.card-ping` 只能是裸字符串；`hana.card-keyboard-active` 在软键盘弹出时可以发 `{active:true}`。
4. `state.set` 的「不落宿主存储」意味着：宿主若要在页面重载后恢复卡片状态，只能自己留快照（本地层）。

## S2 实施记录：卡片表面（2026-12-19 傍晚）

- **渲染内核：表面用系统 WebView（不是 GeckoView，ADR-0015）**。理由：桌面是 Electron（Chromium），系统 WebView 同内核，卡片才能渲染得 1:1；S0 已在真机 Android 12 WebView 114 上验过真卡片 + postMessage 桥；GeckoView 没有 `addJavascriptInterface`，桥要绕 WebExtension，成本高。代价：WebView 版本不可控（老设备偏旧），插件页若是 Vite ESM 需较新 WebView（未验）。整页 `/mobile/` 仍用 GeckoView 回退。这是对 ADR-0008 原倾向的局部偏离，插件页出兼容问题再复议。
- **协议补充（1.5.118-beta，手机 20143，样本 `_lab/probe_card_pkg.html`、`_lab/probe_card_reg.mjs`）**：
  - `messages.blocks[]` 的 `interactive_card` 有两形态：
    - 包卡（本次实测）`{type, cardId, title, packageRef:{fileId, sessionId, sessionPath, entryName}, recipeName, …}`，**没有 code**；`afterIndex` = 页内消息下标（0-based；服务端分页后把 afterIndex 重基为页内相对值，不是消息的绝对 id——样本 startIdx=0 才恰好与 id 相等；>50 条的会话会错位，已改用数组下标）；`sourceIndex`=47 是原始流序号。
    - 代码卡 `{type, cardId, title, code, …}`。
  - 注册包卡 `PUT /api/cards/:cardId {fileId, sessionId, sessionPath, title, varsCss}` → `{ok:true, kind:"package", documentPath:"/api/cards/:id/t/<ticket>/", mobileResourceProtocol:1, initialState, toolBindings, …}`；文档 GET 约 97 KB，CSP 放行卡片自己的 base。代码卡 `PUT {code,title,varsCss}` 无 documentPath → 直接用 `/api/cards/:id`。
  - `varsCss` 照桌面 InteractiveCard 的 THEME_VARS，带新暖纸主题变量（`HanaClient.HANA_CARD_VARS_CSS`）：bg #F5EFE4、bg-card #FBF7EE、sidebar-bg #EFE8DB、text #2A2622、text-muted #6B6158、border #D8CFBE、accent #537D96、green #4A6B4A、danger #8B2C1F、radius-chat-card 4px、space-xs/sm/md/lg 等。
- **客户端（hana-go-app）**：
  - `Models.kt` 加 `CardBlock`（含 `isPackage`）；`HanaClient.parseBlocks`、`registerCard`（返回 `CardDocument{path, initialStateJson}`，`absoluteUrl` 校 host+port 防止跳外域）、`cookies()`、`baseUrl`。
  - `ChatController`：`ChatItem.Card`；`historyToItems` 把块按 `afterIndex` 页内下标插到对应消息之后（对不上任何消息的归末尾，不丢）；`cardDocument()` 后台 PUT，结果按 cardId 缓存（滚回来不重 PUT）。
  - `assets/surface_host.html`：宿主页模板（`__CARD_URL__` / `__SIZING_MODE__` / `__INITIAL_STATE__` / `__BRIDGE_TOKEN__` 由原生替换）。拓扑：WebView `loadDataWithBaseURL(baseUrl + "/")` 载宿主页，里面 `<iframe sandbox="allow-scripts">` 指向卡片文档。能力应答：`host.capabilities` 的能力字按桌面真实枚举返回**字符串**（`state:'available'`、`invoke:'requires_host'`、`openLink:'available'` 等；清单模板卡会直接读 `capabilities.state !== 'available'` 然后自毁）；`state.get`/`state.set`（初值用 PUT 返回的 `initialState` 填，只存本页内存，不落宿主存储）、`data.get` 回 `CARD_HOST_DATA_REQUIRES_HOST`（让卡保留内嵌快照）、`link.open` 只放行 http/https、`emit`/`track` 透传 native；`tool.invoke` / `run.*` / `net.request-access` 拒绝；失败信封带 `result:{}`。收到 `hana.card-resize` 设 iframe 高（封顶 900）并 `HanaSurface.onEvent(token, json)` 通知原生（一次性随机 token 校验，卡 iframe 是 opaque origin 读不到它）；load 后发裸字符串 `hana.card-ping`（0/120/500 ms 三发）。另挂 `window.HanaSurfaceHost`（ping / setKeyboardActive / snapshot）留给以后。
  - `SurfaceUi.kt`：`InlineCard`（桌面 InteractiveCard 样式：bg-card #FBF7EE、0.5px #D8CFBE 边、4px 圆角、1dp 柔影；「⤢」展开按钮放在卡片外侧 22dp 列，不挡卡片交互）；`CardFullSurface`（全屏 Dialog、viewport 模式 WebView、44dp 顶栏返回 + 标题）；`HanaWebSurface`（CookieManager 同步 hana_session/hana_device + `setAcceptThirdPartyCookies(true)`、只拦截非本机 URL 走外链且 `openExternal` 再校 http/https、处理 `onRenderProcessGone` 不让渲染进程崩掉整个 App、`update` 按 hostHtml 变更重载、`onRelease` 时摘接口/停载/销毁）。
  - **视觉 1:1**：新增 `HanaTheme.kt`（「新暖纸」token，来自 `desktop/src/themes/new-warm-paper.css` + `styles.css`），`ChatUi.kt` 全面重绘（登录页已随 ADR-0012 退役；初始化页另见 `design/hana-style.md` 与 `design/onboarding.md`）：会话列表（sidebar 底 #EFE8DB、44dp 顶栏、6dp 连接点）、聊天页（44dp 顶栏、user 气泡 rgba(0,0,0,0.045) 8×16 内边距 4px 圆角右对齐、assistant 无气泡衬线 15sp/26sp 浓墨、思考/工具折叠、composer 圆角 6dp（--radius-chat-surface）bgCard 壳 + 30dp 方圆角 accent 发送钮、输入 16sp、会话行 2px 圆角 13sp 标题）、纸色系统栏。「1:1」以 oh_ref 里的桌面 CSS 为准；聊天顶栏在桌面源码里无直接对照（桌面是 titlebar + 消息头像行），属手机版式。
- **待做**：插件 page / widget / 设置 tab 接入（同一 WebSurface + plugin SDK 封包桥）；InlineCard 的 `hana.card-action` 交互回传（目前只留口子，未实现）；审批条；断线重连；S3 池化。
- **真机半验（2026-12-19 18:55–19:00，BRE-AL80）**：新暖纸会话列表 / 聊天页渲染正常（`_lab/s2_list.jpg`、`_lab/s2_chat.jpg`）；重装重启后免登 OK；show_card 卡片位置与外壳样式正常，**但卡片内容区空白**。logcat：iframe load 已触发、宿主页与卡片文档 200（403 只是 /favicon.ico）、无 jsError；本地 Chrome 同宿主页 + 卡片文件渲染正常（`_lab/hosttest.png`）。已加诊断（debug WebView 远程调试 + 宿主页上报 iframe rect/window/dpr/每条卡片消息；APK 已构建未装）。**暂未定位，等初始化做完再回来**：优先用 CDP 看 iframe 内部布局/颜色/是否被 sandbox 挡了渲染或消息。USB 频繁掉线（上线几分钟即消失）。
- **卡片内容区空白：定位与修复（2026-12-20，x86_64 VM）**
  - 复现：VM（BlissOS 15 / WebView 129）装诊断版，同一张笔记卡（`c_mxvbxz2g_1_q33h`）内嵌区同样空白，盒子高度已到 368（resize 到了）。
  - CDP（`adb forward tcp:9222 localabstract:webview_devtools_remote_<pid>` → `/json` → `Page.getFrameTree` + 子 frame `Page.createIsolatedWorld`）：卡片 iframe 文档完整（bodyText「笔记卡片 / 盖时间戳」、7 段脚本、`img.naturalWidth=2172`、input/textarea/button 都有 rect）；但宿主页 `getComputedStyle(html).height` = `0px`、`body` = `0px`（`window.innerHeight` = 368、`frame` rect [0,0,362,368]）；`body{overflow:hidden}` 把在流里的 iframe 整块裁掉。实验：给 frame 加 `position:fixed` 就能画出来；把 html/body 高度写成 px 也能；`100vh` 同样 = 0；iframe 的 sandbox 属性不是原因（去掉仍空白；新建同款 iframe、视口已非 0 后再载就能画）。
  - 根因（由表现 + 社区同类问题一致推断，修复后实测吻合）：Compose `AndroidView` 给视图套 `WRAP_CONTENT` 的 LayoutParams；Chromium 用它做首帧视口（初始布局）时高度算 0，把 `height:100%` / `vh` 焊死为 0（同类：SO 77867390、didi/dimina #150、RevenueCat/purchases-android #3819）。
  - 修复：`HanaWebSurface` 建 WebView 时显式 `layoutParams = ViewGroup.LayoutParams(MATCH_PARENT, MATCH_PARENT)`（`SurfaceUi.kt`，7 行）。修后 VM：`html/body` 计算高度 368（随 WebView 高度走，`diag frameLoad` 的 bodyH 也从 0 变 48→368）；内嵌卡片出图、标题「测试」、输入框占位、盖时间戳；全屏 `CardFullSurface`（body.viewport → iframe height:100%，412×678）同样正常（VM 桌面任务栏盖住窗口底部约 20px 是窗口化产物，真机由 systemBarsPadding 管）。`testDebugUnitTest` 通过。诊断代码保留（debug 远程调试 + 宿主页 diag 上报）。
  - 待办：BRE-AL80 真机（WebView 114）复验；`state.set` 交互（清单卡）；卡片内 `hana.card-action` 回传。
- **未验**：`state.set` 在真卡上的交互（清单卡）；CookieManager 下卡内子资源（本次只看到卡内图片 asset 载入成功，`img.naturalWidth=2172`）；BRE-AL80（WebView 114）未复跑（VM 已验证，PEQM00 已验）。
- **真机复验（2026-12-31，OPPO PEQM00 / Android 13，系统 WebView 103.0.5060.129）**：装 online debug 包（本地构建）后内嵌卡片与全屏卡片都正常出内容（「A SMALL HELLO / 你好，ji。」）；卡片内容区空白在真机确认已修。仍未验：`state.set` 真卡交互、CookieManager 下卡内子资源。

## 待办：折叠屏适配（2026-12-26 记，M2 内、S3 池化之前）

结论：我们的结构（单 Activity + Compose + 引擎驻前台服务 + Web 表面）对折叠屏友好，成本在壳层。两个先决约束是「Activity 不能被重建」和「WebView 不能被重建」。排在 S3 之前，因为池化的生命周期策略一上来就要面对形态切换的尺寸跳变。

- **Manifest 缺口（先补）**：现在 `android:configChanges="orientation|screenSize|keyboardHidden"`。展开内屏除了 screenSize 还会改 `smallestScreenWidthDp`（可能还有 screenLayout / density），缺项会让 Activity 被系统重建：WS 断线（重连未做）、滚动位置丢、所有 WebView 表面重建、卡片 DOM 状态归零（卡片状态不落宿主）。补全官方建议的 `screenSize|smallestScreenSize|screenLayout|orientation`，再加上现有关键盘项与 `density`（注意加 density 后资源不会自动重载；或者先不加 density），在 `onConfigurationChanged` 里自己处理。Activity 重建不杀引擎（`HanaEngineService` 是前台服务，`EngineHost` 单例）。另：`uiMode` 也没写——系统切深浅色会重建 Activity 并因 `MainActivity.onCreate` 再 `GeckoRuntime.create` 而崩（`IllegalStateException: Only one GeckoRuntime instance is allowed`，见 `04-handoff.md` 已知缺口）；补 `configChanges` 时把 `uiMode` 一并带上。
- **2027-01-01 进展**：`configChanges` 已补成 `orientation|screenSize|smallestScreenSize|screenLayout|keyboardHidden|uiMode`（`density` 仍未加）；`GeckoRuntime` 已收成进程级单例（Activity 重建不再崩）。`onConfigurationChanged` 自处理、`WindowInfoTracker` / 双栏与半折叠布局、WebView 不重建仍未做。
- **信号**：`Configuration.screenWidthDp` / `smallestScreenWidthDp` 决定宽度分级（<600dp compact，单栏）；`androidx.window:window`（需新增依赖，当前 `build.gradle.kts` 还没有）的 `WindowInfoTracker.windowLayoutInfo` 取 `FoldingFeature`：`state`（FLAT / HALF_OPENED）、`orientation`（水平=上下、竖直=左右）、`bounds`（铰链区）、`occlusionType`（FULL 要避让 / NONE 只是折痕可跨）。要收 configuration 变更版的流，不能只在 onStart 读一次。
- **布局**：合上保持现在的单页导航（列表 → 聊天）；展开 ≥600dp 切双栏（左会话列表 / 右聊天，顺带覆盖一部分超宽布局）；HALF_OPENED 水平铰链做「上半内容 + 下半输入区」、竖直铰链左右分工，内容避让铰链 bounds。半折叠姿态优先级低于双栏。
- **Web 表面不重建**：切布局时聊天树的 WebView 不能因为换分支被销毁（AndroidView 重建 = 卡片状态丢）。保法：WebView 留在同一 composition 位置（`movableContentOf` 或把节点状态提到 Activity 级 ViewModel），只改宽度约束。尺寸变化走已有的 `hana.card-resize` 上报。
- **验证缺口**：没有折叠屏真机（BRE-AL80 是直板）。可用 Android Studio Resizable 模拟器（Fold/Tablet 形态）或 BlissOS VM 改尺寸；但 `adb shell wm size` 只出窗口变化、不给 `FoldingFeature`，铰链相关只能靠模拟器或真折叠设备验。
- **风险待验**：targetSdk 28 在 Android 12+ 大屏兼容模式。我们没锁方向（代码里也没有 `requestedOrientation`）、没设 `maxAspectRatio`、没 `resizeableActivity=false`（API 24+ 默认 true），按官方文档属可调整大小、不进信箱模式 / 尺寸兼容模式，需实测确认。华为内屏「平行视界」可能强制双栏，要跟自绘双栏撞不撞在真机上看。外屏约 360dp，现在的聊天页版式是按 VM 上约 412dp 宽调的，外屏要复查边距与 composer。

## 待办：右侧工作室（2027-01-01 记，归 M3）

结论：桌面会话右侧那块（中文包的键名 `rightWorkspace`，标签叫「右侧工作室」）之前在我们所有文档里都零出现（`rightWorkspace` 这个部分和「右侧工作室」这个说法零命中；搜索只找到左侧抽屉与设置页的双栏，黑板 / `chalkboard` 作为「工作室」tab 的内容在本文与 `design/settings.md` 里已有提及）。2027-01-01 定：**归 M3，移动端像左侧会话抽屉那样做右抽屉**。

- **桌面构成**（从 1.6.74-beta 中文语言包核对）：两个 tab「对话文件 / 工作室」（`rightWorkspace.tabs`）；区块：进程（todo）、子对话、子助手、Workflow、本次对话（模型 / 授权目录）；面板菜单：浏览器 / 预览 / 后台任务 / 终端 / 工作区 / 改动（`chalkboard.panelMenu`，挂在「工作室」tab 黑板标题栏的右槽位菜单上）；「笺」的收起 / 展开。
- **形态**：窄屏从右侧拉出抽屉（end drawer），和左侧会话抽屉同一套往返手势与圆角规则（圆角跟 `HanaRadiusDp` 走）；宽屏 / 折叠展开时是否常驻右栏后议。
- **实现注意**：Compose 的 `ModalNavigationDrawer` 同时只支持一侧，左右两个抽屉要么自己处理（两个 drawer 状态互斥），要么手写一个右抽屉；右侧边缘手势要避开系统返回手势区。
- **内容归属**：
  - 对话文件（`sessionFiles`，含中间产物分组、搜索、排序、预览、打开、定位、下载、复制路径 / 复制 N 个路径、发送到 Bridge、钉为卡片、过期状态）、进程（`todos`）：`GET /api/sessions/messages` 已经有这两个字段，数据现成，可以早做。
  - 浏览器 / 预览：复用 FullSurface Web 表面（S2 已落地；容器层可复用，浏览器地址栏与文件预览的具体形态实现时定）。
  - 终端 / 工作区 / 改动 / 后台任务：等 shell 沙盒那件事有解（`bwrap` 已判死路，`exec_command` 现在报 `EXEC_COMMAND_EXIT_NONZERO`）。
  - 子对话 / 子助手 / Workflow：依赖多 Agent 能力（M3 现列「多 Agent 切换、记忆浏览」，这几个未单列，排期待定）。
  - 本次对话的模型 / 授权目录：与设置页的模型、权限有重叠，并到设置页或在这里给入口待定。

