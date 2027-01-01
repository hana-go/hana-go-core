# 设置页

2027-01-01 起议。方向已定（分页 + 宽屏侧边导航 + 折叠屏切换）；第一版已落地并真机验过壳侧页面，见文末「进度」。

## 参照：桌面版设置

桌面设置是「左侧搜索 + 分组导航 / 右侧选中项详情」的双栏浮层（2027-01-01 截图）：

- 左栏顶部搜索框「搜索设置」；导航分组——「我与助手」（我 / 助手 / SuperAgent / 工作 / Code / Studio）、「应用」（通用 / 界面 / 安全 / 无限黑板 / 管理员通道 / 快捷回复 / DeepSeek 工具集 / 改动审阅 / Hanako2DSH / Flomo / PC Status / Token 用量 / 视频理解 ……），条目带图标，选中项高亮。
- 右栏是选中项的详情：标题 + 「保存」+ 分组卡片；卡内每个字段一行（左侧字段名 + 说明文字，右侧输入框）。

代码出处与引擎接口（快照 `9a6cabf` 核对）：

- `desktop/src/react/settings/SettingsNav.tsx` 的 `TAB_ITEMS` 是桌面设置条目表。该快照是 17 个扁平条目（agent / me / interface / general / browser / work / skills / mcp / bridge / providers / media / sharing / access / plugins / experiments / security / about）；截图里的桌面已分组并多出插件条目（无限黑板、Flomo、PC Status 等），说明插件会往导航里加项。
- 插件设置 tab：`GET /api/plugins/settings-tabs` 返回 `{ pluginId, id, title, icon, nativeComponent }`。`nativeComponent` 是桌面端的 React 组件名（`core/plugin-manager.ts` 里 settingsTab 只收内置插件且要 full-access），**手机端拿不到同名组件，不能直接复用**。
- 插件配置另有 REST：`GET /api/plugins/:id/config-schema`、`GET /api/plugins/config-schemas`、`GET|PUT /api/plugins/:id/config`。schema 是 JSON Schema 子集（string / number / integer / boolean / object / array，`normalizePluginConfigSchema`），能撑一个通用表单；能覆盖多少插件设置页未核。
- 其余桌面 tab 的接口（providers / models / preferences / bridge / mcp 等）都在引擎 `/api` 下，壳用 loopback token 可达。

## 应用（Hana v2 Apps）的设置贡献

截图的「应用」组（PC Status、无限黑板、管理员通道、Flomo、Token 用量、视频理解……）来自 Hana v2 Apps 的 `contributes.settings`，不是核心 tab。手机引擎 1.5.118-beta 的 bundle 里已有这套路由（2027-01-01 核对）：

- `/api/apps`（含 `/api/apps/:appId/settings-schema`、`/api/apps/:appId/storage/:scope`、`/api/apps/:appId/ui/...`）
- `PUT /api/settings/contributions/:id/config`（设置贡献的 kind 有 `schema` 与 `native` 两种）
- `/api/plugins/settings-tabs`、`/api/plugins/:id/config-schema`、`/api/plugins/:id/config`

应用的设置贡献分三类，手机端的处理不一样：

| 形态 | 例子 | 手机端 |
| --- | --- | --- |
| `contributes.settings.schema`（字段表） | PC Status（manifest 里 type/title/description/default/min/max/enum 都有） | 可用通用原生表单渲染 |
| `contributes.settings.ui.route`（自定义页） | 待核 | WebView 载 app 的 ui 页 |
| `native` / 插件 `nativeComponent` | 桌面专用 | 手机端渲染不了，只能降级 |

这修正了 `06-surfaces.md` 之前「设置里的插件 tab 走 FullSurface（Web 表面）」的一刀切说法：schema 型可以原生，自定义页才走 Web 表面。

## 已定方向（2027-01-01，季）

- **分页形式**：设置首页是条目列表，点条目进详情页。
- **宽屏上侧边导航**：屏幕够宽时左栏导航 + 右栏详情（桌面式双栏）。
- **折叠屏合上/展开的切换要处理好**。
- **搜索要做**（2027-01-01）：沿用桌面——左栏顶部「搜索设置」框，结果列表显示标题 + 路径，点结果跳到对应条目。桌面实现是静态索引（`settings-search-index.ts`：条目 `tabId` + 标题 + 路径 + 别名/aliases，中英文都收）+ 导航项动态加入；手机第一版把索引简化成条目级也可，但交互（搜索框 + 结果列表）照桌面。
- **入口**：抽屉底部右下角（对应桌面的侧边角落）。
- **交互习惯沿用桌面版**（每页带「保存」、分组导航、字段行「左名+说明 / 右输入」）。

## 形态与路由（草案）

- 断点：宽度 ≥ 600dp 用双栏（和 `06-surfaces.md`「待办：折叠屏适配」的宽度分级同一套）；窄于它用单栏分页。
- 状态：`设置是否打开` + `当前选中条目`。设置是同一个 Activity 里的一层，不开新 Activity（引擎、聊天、WebView 状态都不丢）。
- 窄屏：列表页 ↔ 详情页；返回键 详情 → 列表 → 退出设置。
- 宽屏：左栏常驻、右栏详情；返回键直接退出设置。
- 跨形态切换时保留选中的条目：
  - 窄屏在详情页时展开 → 双栏并高亮该条目；
  - 宽屏合上 → 留在该条目的详情页（返回回到列表）；
  - 窄屏在列表页时展开 → 右栏选中什么（第一项？上次访问项？）待定。
- 入口：抽屉底部右下角（已定）。
- 返回键优先级：设置最外层 > 抽屉 > 会话。

## 条目与数据来源（候选，待定第一版范围）

- **壳侧**（本地 `InitPrefs`，立即生效）：外观（浅色/深色/跟随系统 + 雷霆大圆角/液态玻璃开关）、能力与权限（复查通知权限）、引擎（状态/重新下载/重启/日志）、关于。
- **引擎侧**（`HanaClient` REST）：模型与服务商（复用 onboarding ④ 的 `ProviderPresets` / `ProviderClient` 与 `SetupWriter` 的写入路径）；后续：多 agent、记忆、Bridge 等。
- **插件 / 应用侧**：来自 `/api/plugins/settings-tabs` 与 `/api/apps`；`nativeComponent` 不能复用 → 待定（按 `config-schema` / `contributes.settings.schema` 通用表单 / 自定义 `ui.route` 走 WebView / 只读提示「去桌面端改」）。
- 搜索：做（见上）；索引内容是否做到字段级待定（桌面是字段级）。

## 实现注意

- `HanaTheme` 的外观状态现在由 `HanaRoot` 里的 `themeMode` / `glassUi` 驱动（读写 `InitPrefs`）。设置页要共用这一份状态，不能自己再 remember 一份，否则改完不生效。
- 引擎配置写入照 `SetupWriter` 先例（`PUT /api/agents/<id>/config`、`PUT /api/preferences/...`）。
- 详情里若用 WebView（插件表面），折叠形态切换时不能重建（`movableContentOf` 或把状态提到 Activity 级），对应 `06-surfaces.md` 折叠屏待办的「Web 表面不重建」。

## 未决

1. 应用（Hana v2 Apps）里 `app-ui` 型（如 Token 用量）与 `native` 型的设置页：手机端要不要接（WebView / 降级提示）。
2. 「我与助手」组：两页已在 0.6.0 落地（见上）；「想做的事」开关与新建/头像上传/导出助手还没做。
3. 搜索索引粒度：第一版只做条目级（标题 + 别名），桌面是字段级。
4. `06-surfaces.md` 里「设置里的插件 tab 走 FullSurface（Web 表面）」的原假设要改：schema 型贡献可以走原生通用表单，只有自定义 `ui.route` 才走 Web 表面。
5. schema 里的 `object` / `array` 字段本版跳过（不画、不提交）；敏感字段在 snapshot 里是否真值、`sensitive` 字段保存时是否要特殊处理，待核。
6. 模型保存后 Key 是否仍有效未单独验证（未改 Key 就不回写，不碰原值）。

## 进度（2027-01-01 第一版，已经真机验过壳侧页面）

- **入口**：会话抽屉右下角「⚙ 设置」（对应桌面侧边角落）。
- **布局**：`SettingsUi.kt` 的 `SettingsScreen`；宽度 ≥ 600dp 双栏（260dp 导航 + 右详情），窄屏 列表 ↔ 详情；入口状态只两个：`selectedId` + `detailShown`。跨形态：窄屏在详情时展开 → 双栏高亮同一条目；宽屏合上 → 留在当前详情页；返回键：详情 → 列表 → 退出设置（设置最外层）。导航行高亮规则：宽屏左栏常驻，高亮当前条目表示「现在在哪」；窄屏列表是整页，不保留上次选中的高亮，只做按下反馈（浅底色 100ms）。
- **过渡**（2027-01-01）：窄屏列表 ↔ 详情用 `AnimatedContent`（淡入 250ms + 横向 1/16 滑入，进详情从右、回列表从左）；宽屏右栏换条目淡入淡出（250/150ms）；导航行背景与字色用 `animateColorAsState` 100ms。
- **搜索**：导航顶「搜索设置」框，本地过滤标题 + 别名（条目级，不做字段级）；清空按钮同桌面。
- **条目**（「我与助手」组，2027-01-01 加，0.6.0 首次上）：
  - 我：个人资料（名字 → `PUT /api/config {user:{name}}`；关于你 → `GET/PUT /api/user-profile`）、我的一天什么时候结束（`day_boundary_hour` 0–8，`PUT /api/config`，选即存）、Token 用量（`GET /api/usage/llm/summary?since=`、`GET /api/usage/llm/daily?since=&until=`：四个数 + 近 30 天每日活动热图 + 「刷新用量」）。头像上传、账号区块不做（桌面自己写「未配置账号服务」）。
  - 助手：顶部 agent 横条（`GET /api/agents?projection=mobile-settings`）；名字（`agent.name`）、助手模型（`models.chat {provider,id}`，无供应商时给提示）、思考强度（`thinking_level` **全局** off/low/medium/high/max）、身份简介（`/api/agents/:id/identity`）、AGENTS.md（`/api/agents/:id/agents-md`）、保存一起改；记忆：启动记忆开关（`memory.enabled`）、编译记忆文本（`GET /api/memories/compiled`）、指定记忆（`pinned` 读写，客户端读→改→整表 PUT）、清除记忆（`DELETE /api/memories`，两次确认）；经验：启用开关（`experience.enabled`，开后才 GET/PUT `/api/agents/:id/experience`）；工具调用模式（`tool_call_mode`：minimal 极简 / light 轻量 / standard 常规 / full 全量，选即存）。不做：「想做的事」开关（引擎字段未确认）、新建助手 / 上传头像 / 导出助手。
- **条目**（「应用」组）：
  - 外观：主题三选一 + 雷霆大圆角 / 液态玻璃开关，即时生效（不走保存按钮，与 onboarding 外观页一致）。
  - 模型与服务商：读 `GET /api/agents/:id/config`，显示服务商 / Base URL / API 类型；可改主模型 ID 与 API Key，保存走 `PUT /api/agents/:id/config`（只写 `providers.<name>.{base_url,api,api_key}` 与 `models.chat{id,provider}`；API Key 没改动就不带 `api_key` 字段；主模型改了才顺带 `PUT /api/preferences/models` 把 utility 指过去；不重写 `providers.<name>.models` 与 `api.provider`）。
  - 引擎：状态 / 端口 / 进度 / 错误，重试或下载引擎，日志（`EngineHost` 环形缓冲）。
  - 权限：通知授权状态（回到页面重查）+「去授权」跳系统通知设置。
  - 关于：应用版本号、引擎版本（2027-01-01 加，见 `update.md`「进度」）、引擎端口、更新渠道、更新状态区；底部「历史版本 ›」进单独一页（页标题变「历史版本」、返回链接变「‹ 关于」）。
  - 应用设置贡献：`GET /api/settings/snapshot` 的 `contributedSettingsTabs` 里 `kind == "schema"` 的自动列出（PC Status、Flomo 等），通用表单：boolean → 开关，number/integer → 数字输入，string → 输入框（`sensitive` 当密码框），有 `enum` 的当选项列表；只画 boolean / integer / number / string，schema 里的 object / array 字段跳过、不提交；保存 `PUT /api/settings/contributions/:id/config {values}`，成功后把新 values 写回内存里的贡献列表（离开再进来不会回旧值）。
- **自动保存与底部提示**（2027-01-01）：「我」「助手」两页所有改动即改即存——开关/选项/下拉选即写，文字输入停手 1 秒后自动保存，去掉了保存按钮；保存成功时设置浮层底部出一行小字「已自动保存」（1.8s 后消失），失败红字「保存失败：原因」并回滚控件。外观页的主题 / 玻璃开关、关于页的更新渠道切换也接这条提示。「模型与服务商」仍保留它自己的保存按钮。
- **代码**：`app/src/main/kotlin/com/hanago/app/SettingsUi.kt`（新）；`ChatUi.kt` HanaApp 入口与抽屉；`MainActivity.kt` 把主题/玻璃/引擎状态传进 HanaApp；`data/HanaClient.kt` 加 `listSettingsContributions` / `saveSettingsContribution`；`data/Models.kt` 加 `SettingsContribution`；`InitUi.kt` 能力清单/授权两个 helper 改 internal 共用；单测 `SettingsLogicTest`。`:app:testOfflineDebugUnitTest` 通过。
- **没做**：`app-ui` / `native` 型贡献；「我与助手」组；字段级搜索；折叠形态切换的 WebView 不重建（本版没有 WebView 详情页，之后接 `app-ui` 时再做）。
- **真机验证（2027-01-01，OPPO PEQM00 / Android 13，online debug 包）**：
  - 入口：抽屉右下角「⚙ 设置」→ 设置列表（设置 / 搜索设置 / 应用分组 / 5 个条目）。
  - 外观：浅色 / 深色 / 跟随系统切换即时生效，系统栏跟着变；玻璃开关打开后大圆角 + 高亮描边；两者落盘，force-stop 重开后保持。跟随系统 + `cmd uimode night yes/no` 不崩（详见 `04-handoff.md` 深浅色一条）。
  - 模型与服务商：读出真实配置（deepseek / https://api.deepseek.com / openai-completions / deepseek-flash）；API Key 用密码框遮蔽显示（引擎返回值不明文展示）；点保存（未改 Key，不写 `api_key`）回「已保存」。
  - 引擎：状态「运行中 · 端口 21484」+ 日志；权限：通知已授权；关于：版本 0.3.0-alpha-1.5.118-beta、端口。
  - 布局：竖屏列表 ↔ 详情（返回键 详情 → 列表 → 退出设置）；`cmd window user-rotation lock 1` 转横屏 → 双栏（左 260dp 导航 + 右详情，当前条目高亮）；横屏点「模型与服务商」再转回竖屏 → 留在该条目详情页；旋转过程中进程 pid 不变（不重建）。
  - 搜索：输入 `model` / `modelmodel` 能过滤（后者无匹配显示「没有找到匹配的设置」）；搜索框清空钮可用。
  - **未真机验**：应用设置的 schema 通用表单（手机的引擎里没装 v2 Apps，`contributedSettingsTabs` 为空，列表里只出现 5 个壳侧条目）；只用 PC 上 HanaAgent 1.6.74 的 `/api/settings/snapshot` 核过字段形状（Flomo / PC Status 等 schema 型、Token 用量 app-ui 型）。
  - 测试中改过的手机设置已恢复：`theme_mode=light`、`glass_ui=false`、`cmd uimode night no`、旋转锁已释放。
