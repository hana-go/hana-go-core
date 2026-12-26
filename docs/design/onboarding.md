# 初始化（首次启动）

2026-12-19 定，ADR-0012。桌面端六步向导 + dsh-go「边解压边设置」的综合版。

> 2026-12-26：流程已重画为 v2（见下节，ADR-0016）。本文「一句话」以下描述的是 v1，仍是当前 `InitUi.kt` / `InitPrefs.kt` 的实现；v2 未实现。

## v2 重画（2026-12-26 定方向，待实现）

手绘图（未入库）的路径，外加补回的外观页：

```text
欢迎(0) → 模式选择(1) → 外观 → 资源下载确认(2) → 模型选择添加(5) → 添加 API key 并连接厂商(7)
→ 初始化助手和用户(8) / 导入助手(9) → 请求权限·手机特色能力(10) → 授权页(11)
→ 资源等待页(12) → engine setup + start(13) → 自动写入配置 → 对话页
```

编号沿用图上页号，跳号 3 / 4 / 6 分别是：官方云敬请期待、其他设备敬请期待、已删掉的「模拟 DSH 登录 DS 号」页。外观页手绘漏了，补在模式选择（本地）之后、资源下载确认之前（也可挪到欢迎页后，暂按前者），让后面每一屏从一开始就是用户选的配色。

已定的点（12-26 答复）：

- 引擎（rootfs）从 APK 内置改为联网下载，同时发一个内置 payload 的 offline APK（同一套代码，构建时带 assets；装了它就走本地解压/安装，不需网络）。下载慢，所以点确认后后台下载，边配置边下载，最后自动完成配置。
- 模式选择页：本地 → 继续；官方云 / 其他设备 → 各自「敬请期待」页，返回即回模式选择页（两项先不做，也不跳走）。
- 外观页保留（位置见上），而且外观里加独立开关「启用雷霆大圆角 + 液态玻璃」；控件模板要跟着改（记在 `02-roadmap.md` 待排期）。
- 补上通知权限（前台服务/常驻通知需要，EMUI 首装弹的就是它）。
- 不做「模拟 DSH 登入 DeepSeek 账号」：不碰 DS 官方 OAuth，模型只留 API Key 一条路。
- 权限两页：10 页勾选要哪些手机特色能力（相机、位置、手机控制……），11 页逐项真申请；10 页没勾任何就跳过 11。
- 12 页等资源，「完成」的判据是下载 + 安装都完成，已完成就跳过；13 页引擎 setup + start；然后把前面攒下的配置写进引擎（身份 / 模型 / setup-complete），进对话页。点「稍后」没下载时，12 页与 13 页一并跳过。
- 壳自己做 provider 连接：「测试连接」「拉模型列表」由壳直接请求 provider（按 `ProviderPresets` 的 api 方言实现，不经过引擎）；身份与模型配置先存在壳里，引擎起来后自动写入，写失败重试。
- 2 页「确认 / 稍后」：确认 = 立刻后台下载（边配置边下）；稍后 = 不下载，走完设置直接进主界面。有人就是想先看看主页面再决定下不下。主界面没有引擎时是空态 + 「下载引擎」提示，点了之后开始下载 → 安装 → 启动 → 自动写入前面攒的配置（等待形态可复用 12 页）。
- 通知权限归在 10 页能力清单里，引擎启动前要到手。
- 外观的「雷霆大圆角 + 液态玻璃」是外观页的独立开关，叠加在浅色/深色/跟随系统之上，不是第三套主题。
- 失败分支沿用 v1 的错误视图（重试 / 查看日志）：下载失败、引擎起不来、收尾写 `setup-complete` 失败。

待定 / 实现前要注意：

- 8 页（初始化助手和用户）括号里的「各项功能的模型」：当前 onboarding 只写 `chat` 与 `utility` 两个槽位（`utility_large` 已废弃），其他槽位要等引擎支持。
- 通知权限与 targetSdk 28：manifest 已声明 `POST_NOTIFICATIONS`，代码里尚无 `requestPermissions`；targetSdk < 33 时系统不会为它弹运行时框（EMUI 的首装弹框是系统行为）。10 页能力清单里通知这一项怎么申请要先在真机验证。
- 门禁竞态：「稍后」→ 主界面空态 → 点「下载引擎」，引擎起来那一刻壳里的配置还没写进去，v1 门禁会把人弹回接模型页或先补记 `setup-complete`。要写死：壳写配置在门禁之前，或 `engine_pending` 时跳过 v1 补判。
- 若 v2 下载也走同一个前台服务，2 → 10 页期间通知可能还没显示（通知权限到 10 页才要）。

v2 要新增的壳状态（`InitPrefs` 扩）：`mode`（local）、`download_confirmed` / `download_skipped`、`permission_caps`（勾了哪些）、`import_source`、`engine_pending`（稍后进主界面、引擎未装）、外观的液态玻璃开关（`glass_ui` 或 `theme_variant`）。`setupComplete` 只在引擎起来、配置写完才写；门禁先看 `engine_pending`（引擎未装 → 主界面空态），再走 v1 那套。

## 一句话

壳是客户端（桌面主进程的位置），页面、状态机、首启判定都在 `hana-go-app`；引擎只提供事实与能力。
鉴权用本机 loopback token，没有登录页、没有密码、没有 cookie 持久化。

## 两条原则

- **归属**：首页需要什么屏、什么顺序、什么时候算完成，全由壳决定。引擎的 `preferences.json` 只记一个完成事实 `setupComplete`，桌面端也会认它。
- **信任**：壳启动引擎后读 `/root/.hanako/server-info.json` 的 `token`；REST 一律 `Authorization: Bearer <token>`。卡片 WebView 要的会话 cookie 用 `POST /api/web-auth/login {"credential": token}` 换（桌面同一条路）。

## 状态划分

壳自己存（`SharedPreferences`，文件 `hana_init`）：

- `welcome_seen`：点过欢迎页的「开始」。进程中途被杀不会重看欢迎页。
- `pending_welcome`：全新安装引擎首次解压时置上，点过「开始」清掉（门禁第 4 条靠它区分全新安装）。
- `setup_step`：并行设置走到哪一页（`appearance` / `identity` / `model` / `finishing`），完成后清掉。
- `key_skipped`：在接模型页点了「稍后设置」，之后启动不再弹模型页。
- `theme_mode`：`system` / `light` / `dark`（外观页）。

引擎给事实：

- 运行环境阶段与进度（`EngineHost`：`INSTALLING` 带百分比 / `STARTING` / `READY` / `ERROR`）。
- `user/preferences.json` 的 `setupComplete`（跟桌面主进程同一读法，壳直接读盘）。
- 有没有可用模型：`GET /api/agents?fresh=1` 的 `chatModel`，兜底 `GET /api/agents/<id>/config` 的 `models.chat`。

## 门禁（`InitFlow` 内，`InitUi.kt`）

每次启动先过这里，规则从上到下第一条命中的生效：

1. 运行环境出错 → 错误页（重试 / 查看日志）。
2. 还没完成且 `setup_step` 有值 → 回到那一页（页面底部带进度胶囊；`finishing` 在引擎就绪时直接收尾）。
3. 端口就绪、`setupComplete=true` → 首页（会话列表）。
4. 运行环境还没装（全新安装，`rootfs.ready` 不存在）：`welcome_seen` 没置位 → ① 欢迎；置位了 → 接着走（按 `setup_step` 或等引擎）。
5. 端口就绪但没完成、也没断点：有可用模型 → 补记完成（`POST /api/preferences/setup-complete`）→ 首页；没有 → ④ 接模型（`key_skipped` 为真则直接首页）。
6. 旧安装升级（rootfs 早已在，没点过欢迎页）→ 不补欢迎页，等端口后按 5 走。

## 流程

```text
启动 → 门禁（InitFlow）
          │ 全新
          ▼
  ① 欢迎 ─[开始]→（记 welcome_seen；后台解压已在跑）
          │
          ▼
  ② 外观 ── 底部胶囊 ◔ 运行环境 xx%
          │
          ▼
  ③ 身份 ── PUT /api/agents/<id>/config
          │
          ▼
  ④ 接模型 ──[稍后设置]→ 记 key_skipped
          │
          ▼
   解压/引擎就绪？
     ├─ 是 → 收尾（POST /api/preferences/setup-complete）→ 首页
     └─ 否 → ⑤ 等待页（光环 + 百分比 + 「完成后自动进入」）→ 自动 → 收尾 → 首页
```

任意时刻失败：错误视图（重试 / 查看日志）。升级、重置、重装（以后）：只解压，不进初始化。

## 页面

### ① 欢迎（全新安装只出现一次）

品牌标、一句话（「Hana 在这台手机上运行，数据留在本机」）、「开始」。点下记 `welcome_seen`，同时把进度交给后台解压（前台服务已经在跑）。

### ② 外观

浅色（新暖纸）/ 深色（青夜）/ 跟随系统。点一下整个引导页即时换色；只有「继续」。

### ③ 身份

- 称呼（必填）
- 助手名（默认 Hanako，可改）
- 记忆开关（默认开）
- 引擎没就绪时按钮呈等待态，就绪自动可点。

写入（对齐桌面 NameStep + LocaleStep）：

```json
PUT /api/agents/<id>/config
{
  "user": { "name": "<称呼>" },
  "agent": { "name": "<助手名>" },
  "memory": { "enabled": true },
  "locale": "<设备语言，如 zh-CN>"
}
```

### ④ 接模型（桌面的 Provider + Model 两页合成一页）

1. 选服务商：预设列表（与桌面 `provider-presets.ts` 同一份：ollama / dashscope / openai / xai / gemini / deepseek / deepseek-responses / volcengine / moonshot / kimi-coding / zhipu / siliconflow / groq / mistral / minimax / minimax-token-plan / openrouter / mimo / mimo-token-plan）或自定义（name / base_url / api）。
2. 填 API key → 「测试连接」：`POST /api/providers/test {base_url, api, api_key}`。
3. 测通后拉模型列表：`POST /api/providers/fetch-models {name, base_url, api, api_key}`。
4. 选一个主模型 → 保存：
   - `PUT /api/agents/<id>/config`：`{ api: { provider }, providers: { <name>: { base_url, api_key, api } } }`
   - `PUT /api/agents/<id>/config`：`{ models: { chat: { id, provider } } }`
   - `PUT /api/agents/<id>/config`：`{ providers: { <name>: { models: [<选中的模型条目>] } } }`
   - `PUT /api/preferences/models`：`{ models: { utility: <主模型> } }`（1.5.118-beta 起 `utility_large` 已废弃，传了回 400 `shared model utility_large is no longer supported; set utility instead`；2026-12-19 VM 实测，见 `milestones/M1-x64-vm.md`）
5. 「稍后设置」→ 记 `key_skipped` → 直接收尾。

### ⑤ 等待页

设置都做完而引擎还没好时：光环 + 百分比 +「完成后自动进入」；可离开，好了发通知（可选）。引擎好了自动收尾。

### 任意时刻失败

错误视图：重试 / 查看日志。

## 进度胶囊

- 位于 ②–④ 每页底部：`◔ 运行环境 42%`（解压中，百分比来自拷贝字节 + 解包目录增量对 gzip 解压后大小）。
- 失败时变红；点开是状态弹层（进度 / 日志 / 重试 / 查看日志）。
- 槽位一直保留，胶囊淡出后按钮不会在手指底下跳。

## API 对照（对齐桌面端）

| 动作 | 方法 | 端点 |
|---|---|---|
| 列 agent | GET | `/api/agents?fresh=1` |
| 读 agent 配置 | GET | `/api/agents/<id>/config` |
| 改 agent 配置 | PUT | `/api/agents/<id>/config` |
| 测服务商 | POST | `/api/providers/test` |
| 拉模型列表 | POST | `/api/providers/fetch-models` |
| 写辅助模型 | PUT | `/api/preferences/models` |
| 完成初始化 | POST | `/api/preferences/setup-complete` |
| 换 Web 会话 cookie | POST | `/api/web-auth/login {"credential": "<token>"}` |

## 不做的桌面步骤

- 独立 Locale 页：界面语言跟系统，locale 在身份步写入。
- Workspace 页：用引擎首启默认工作区（`first-run` 已写入 agent config 的 `desk.home_folder`）。
- Tutorial 页。
- 局域网连服务器：以后再说。
- 密码 / 密码登录页 / cookie 持久化：壳走 loopback token，不需要。

## 核实状态

2026-12-19 晚，x86_64 虚拟机（BlissOS 15.9.2，见 `milestones/M1-x64-vm.md`）冷装跑通了整条初始化流程（欢迎 → 外观 → 身份 → 接模型 → 等待 → 会话 → 对话），下列已被实测确认：

- `/root/.hanako/server-info.json` 的 `token` 读取（启动后才有）。
- `PUT /api/agents/<id>/config`（身份、provider、`models.chat`）的返回与生效。
- `POST /api/providers/test` / `fetch-models` 在 1.5.118 上的响应（DeepSeek：`deepseek-flash`、`deepseek-v4-pro`）。
- `POST /api/preferences/setup-complete`（重启后 `setupComplete` 保留）。
- `PUT /api/preferences/models` 只发 `utility`（`utility_large` 已废弃，传了 400）。

仍待：
- arm64 真机（BRE-AL80）复跑整条流程（真机尚未实跑这个流程）。
- `POST /api/web-auth/login {credential: token}` 换 cookie 的实际效果——VM 流程里 `exchangeWebSession` 未报失败，但卡片渲染未验（卡片内容区空白在查，见 `06-surfaces.md` S2 记录）。
