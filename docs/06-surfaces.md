# 技术规划：原生宿主与 Web 表面（M2 起）

状态：草案（2026-12-19），与 ADR-0011 配套。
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
  ├─ 会话列表 / 消息流 / 输入 / 审批 / 设置框架   原生 View（Compose 或 View 体系，S0 定）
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

### 1. 渲染内核（S0 必测）

ADR-0008 选 GeckoView 的理由是系统 WebView 版本不可控（雷电 9 里是 Chrome 91，Hana 前端用了 `Object.hasOwn`、`findLast`）。M2 的表面内容分两类：

- 卡片页：纯内联 HTML/SVG，脚本是 ES5 级别（高度上报），老 WebView 大概率也吃。
- 插件页：可能是 Vite 构建产物（ES module、`modulepreload`），系统 WebView 旧版会崩。

待测：GeckoView 同一 `GeckoRuntime` 下多 `GeckoSession` 的内存与创建开销 vs 系统 WebView。倾向：全部表面统一用 GeckoView（与整页同一内核，少一套兼容问题）；若多实例成本不可接受再评估「表面用系统 WebView + 对插件页做兼容下界」，但走这条路要先按 ADR-0008 复议（系统 WebView 版本不可控那条理由还在）。

### 2. 桥接（宿主侧）

- 卡片：按 1.5.118 实测，要处理 `hana.card-resize`（{ height, width }）、`card:sizing-mode(-request)`、`hana.card-action(-result)`、`hana.card-state-snapshot(-request)`、`card:request/response` 等（详见 1.5.118 卡片文档的四段 host script；main 分支只有 `hana.card-resize` 加 `hana.card-ping`）。
- 插件 SDK：按 desktop 的宿主实现补能力清单，来源 `desktop/src/react/plugin-ui/plugin-ui-host-controller.ts`、`desktop/src/react/hooks/use-plugin-iframe.ts`、`PluginPageView.tsx`、`PluginWidgetView.tsx`。S0 把清单抄进本文附表。
- 实现方式：表面页面在 WebView 里由宿主注入一段 shim（监听 `message`、整理后转发给原生），或直接包一层宿主 iframe（复刻桌面「父页面 + iframe」的拓扑，`window.parent` 语义一致）。

### 3. 池化与状态

- 每个 Web 实例约 30 到 60 MB 内存。同时存活的表面要设上限（S3 定数），不可见的不销毁只离屏还不够，得看内存。
- **有状态的卡片不能随便回收**：卡片状态只在 DOM。滚出视口的卡片一旦销毁，用户勾的清单、填的字就没了。策略（S3 定）：时间线里只回收「无交互」的卡片（纯展示、Agent 生成的静态图/文案），或回收前把表单状态快照下来；滑出即让位给新实例。
- 插件表面同理。

### 4. 认证与 cookie

- 表面 WebView 走 `/api/...`，需要会话 cookie（`web-auth` 登录后的 HttpOnly SameSite=Strict cookie）。壳在进入表面之前先 `POST /api/web-auth/login` 拿 cookie 塞进 CookieManager（GeckoView 对应 Cookie 存储），或直接让表面先过登录页。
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

## 分步实施

- **S0 勘察与试验**：bridge 能力清单已入附录；手机实测 `POST /api/web-auth/login` → `PUT/GET /api/cards/:id` 已通过（1.5.118 结果见「实测差异」）。剩：通读 1.5.118 卡片文档的四段 host script；三项真机内核试验（GeckoView 多 Session 内存、WebView 带 cookie 访问 127.0.0.1 动态端口、加载一张真卡片）。
- **S1 原生骨架**：会话列表、会话数据（REST + WS）、消息流（文本 / 流式 / 思考折叠 / 工具折叠）、输入框、审批条（原生）。验收：用原生界面完成一轮带工具调用的对话。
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

- 渲染内核：GeckoView 多 Session vs 系统 WebView 兼容（见要点 1）。
- 卡片状态只在 DOM：回收即丢；池化策略是 S3 的硬骨头。
- 插件 SDK 桥的能力清单已核（见附录）；剩宿主侧实现与真机实测。
- 系统悬浮窗权限、EMUI 白名单、输入法焦点。
- 内存：每 Web 实例 30 到 60 MB，8 GB 手机上同时开 2 到 3 个表面要实测。
- 卡片 GET 在 LRU 空时 404：渲染前必须先 PUT（桌面渲染器也是这么做的）。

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
- S0 剩下的：通读 1.5.118 卡片四段 host script；真机实测（GeckoView 多 Session 内存、WebView 带 cookie 访问 127.0.0.1 动态端口、加载一张真卡片）。
