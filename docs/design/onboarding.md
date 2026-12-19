# 初始化（首次启动）

2026-12-19 定，ADR-0012。桌面端六步向导 + dsh-go「边解压边设置」的综合版。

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
