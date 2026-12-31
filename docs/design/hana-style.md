# HanaAgent 界面风格提取（原生壳用）

2026-12-19。来源：桌面端 HanaAgent 源码（`_lab/oh_repo` sparse clone）
`desktop/src/styles.css`（设计系统 token + `.onboarding*` / `.ob-*` / `.hana-toggle`）、
`desktop/src/themes/new-warm-paper.css`、`themes/midnight.css`、
`ui/Button.module.css`、`components/Welcome.module.css`。
目的：给原生 Compose 壳一套可复用的 token 与组件配方，替换掉 Material3 默认观感。

## 1. 结构 token（与主题无关）

- 间距 4px 网格：2 / 4 / 6 / 8 / 10 / 12 / 16 / 24 / 32 / 40（`--space-*`）；对话列宽 720；onboarding 列宽上限 440，表单 360。
- 字号 6 档（1rem = 16px）：title 16、body 14.4、ui 13.12、caption 12.48、hint 11.2、micro 9.92。onboarding 标题单独 1.25rem = 20。
- 字体：UI 无衬线（Inter → 系统 sans）；标题/装饰衬线（EB Garamond → Noto Serif SC → 系统 serif）；正文阅读衬线 PT Serif；等宽 JetBrains Mono。原生壳用系统 serif/sans 代替，不打包字体。
- 圆角：主题会覆盖。新暖纸把它们压到极方：`radius-sm 2 · radius-md 3 · radius-lg 4 · radius-card 3 · radius-input 2 · radius-chat-surface 6 · radius-chat-card 4`，并且 `border-width 0.5px`。
- 动效：`instant .1s / fast .15s / slow .25s`；缓动 `ease-out cubic-bezier(.16,1,.3,1)` 等；onboarding 每页 `fade-up 10px`。
- 阴影：几乎无（`--shadow: rgba(42,38,34,0.04)`）；只有浮层/菜单用 `0 4px 16px var(--shadow)`。

## 2. 颜色（新暖纸 / 青夜）

| token | 新暖纸（浅） | 青夜（深） |
|---|---|---|
| bg | #F5EFE4 | #3B4A54 |
| bg-card | #FBF7EE | #445560 |
| sidebar | #EFE8DB | #34424B |
| text | #2A2622 | #E1EAF0 |
| text-light | #4A433C | #B7C5CE |
| text-muted | #6B6158 | #A3B5C0 |
| border | #D8CFBE | rgba(170,121,141,.16) |
| accent | #537D96 | #C99AAF |
| accent-hover | #3F6179 | #D8AFC0 |
| accent-light | rgba(83,125,150,.08) | rgba(201,154,175,.11) |
| green | #4A6B4A | #8CC790 |
| danger / coral | #8B2C1F | #C77070 |
| overlay-subtle | rgba(42,38,34,.03) | rgba(255,255,255,.03) |
| overlay-light | rgba(42,38,34,.04) | rgba(255,255,255,.05) |
| overlay-medium | rgba(42,38,34,.08) | rgba(255,255,255,.08) |
| user-bg | rgba(83,125,150,.08) | rgba(170,121,141,.10) |

## 3. Onboarding 页骨架（`.onboarding` / `.onboarding-step`）

- 整页纵向居中列；容器 padding 48 顶部（Windows/Linux 平台 20）、左右 40、底 32；内容列 `max-width: 440px`，flex column，`align-items: center`，`gap: 14px`，可滚动。
- 进度点 `.onboarding-progress`：7×7 圆点、间距 8、下边距 28；当前点 accent 且放大 1.3×，已过点 green，未到 border 色。
- 标题 `.onboarding-title`：衬线、20px、居中、text。
- 副标题 `.onboarding-subtitle`：13.1px、text-muted、居中、行高 1.6。
- 底部按钮区 `.onboarding-actions`：`margin-top: auto`，gap 12，上 padding 16。
- 进页动画：`fade-up 10px`，0.25s ease-out。

## 4. 组件配方（原生 Compose 照此实现）

### 按钮

- 主按钮 `.ob-btn.ob-btn-primary`：背景 accent、纯白字（青夜里是 onAccent 深墨）、字号 13.1、padding 8×25.6、圆角 3（新暖纸 `--radius-md`）；hover 整体透明度 0.9；disabled 透明度 0.4。
- 次按钮 `.ob-btn-secondary`：透明底、text-light；hover 变 text。
- 描边按钮（测试连接）`.ob-test-btn`：bg-card、1px border、圆角 3、padding 5×14、字号 13.1、text；hover 边框 accent；disabled 透明度 0.4。
- 小文本钮 `.ob-key-toggle`：caption 12.5、padding 6×10、1px border、圆角 3、bg-card、text-muted。
- 通用 Button.module.css：primary/secondary/ghost/danger 四变体，focus 2px accent 外框。

### 输入框 `.ob-input`

- 独立小标签在上：`.ob-field-label` 12.5px text-muted；字段列 gap 6；表单列 gap 12、max-width 360。
- 输入本体：字号 14.4、padding 8.8×12.8、1px border、圆角 3、bg-card、text；focus 边框 accent；占位符 text-muted 斜体、透明度 .55。
- 对照：Material 的浮动标签 + OutlinedTextField 大圆角是「安卓默认味」的来源，**不用**。

### 开关 `.hana-toggle`

- 36×20、圆角 5、轨道 overlay-medium；滑块 14×14、圆角 3、白色，距左 3 上 3；开：轨道 accent、滑块右移 16；transition `.25s`；禁用透明度 .35。

### 记忆行 `.ob-memory-row`

- 左右分布；gap 14；padding-top 12；上边 1px border；标题 14.4 text，说明 12.5 muted 行高 1.55。

### 服务商选择 `.ob-provider-trigger` / `.ob-provider-menu`

- 触发器 full width，padding 8.8×12.8，1px border，圆角 3，bg-card，text，右侧 chevron；hover 边框/文字 accent。
- 菜单：边框 1px、圆角 3、bg-card、阴影 `0 4px 16px`；顶部搜索条（底边 overlay-light）；选项 padding 7.2×11.2、13.1px、hover 底色 accent-bg(.06)、selected accent + 500 字重 + accent-bg(.08)；列表最高 190。
- 原生实现：展开时就在触发器下方 inline 展开（不做绝对定位浮层）。

### 模型列表 `.model-list` / `.model-item`

- 容器 1px border、圆角 3、bg-card，最高 260 可滚动；行 padding 9×14、13.1px，行间 `overlay-subtle`；hover accent-bg(.04)；selected 底色 accent-bg(.08) + accent + 500。
- 空态 `.model-empty`：上下 20、居中、muted。

### 已添加模型 `.ob-added-models*`

- 标题 13.1 / 500 + 计数徽标（overlay-light 底、hint 字号、圆角 2）。
- 列表 1px border 圆角 3 bg-card；行 grid、padding 8.8×11.2；主模型行底 accent-bg(.06)；名称 13.1 / 500 省略；id 11.2 muted；「主模型」徽标 accent hint 字号；操作钮描边 2×7、圆角 2。

### 状态文字 `.ob-status`

- 字号 12.5；success=green、error=coral/danger、loading=muted。

### 欢迎页

- 头像 88 圆 + 轻阴影（`0 2px 12px`），下 4；标题同 onboarding 标题；底部远程连接入口是 caption 12.5 muted 的文字钮，hover accent。

> 2026-12-26：计划在外观页加独立开关「启用雷霆大圆角 + 液态玻璃」（ADR-0016），叠加在浅/深/跟随系统之上，不是第三套主题。到时要给本文的圆角 / 阴影 / 描边 token 加一套玻璃材质的取值，并改第 4 节的全部控件模板；真模糊仅 API 31+，低版本降级为半透明 + 高光描边（见 `../02-roadmap.md` 待排期）。

## 5. 原生壳的映射

- Compose 组件（`hana-go-app/.../HanaUi.kt`）：`HanaProgressDots`、`HanaTitle`、`HanaSubtitle`、`HanaPrimaryButton`、`HanaSecondaryButton`、`HanaOutlinedButton`、`HanaSmallButton`、`HanaTextField`、`HanaToggle`、`HanaHairline`、`hanaClickable`。
- 不用 Material3 的 `OutlinedTextField`（浮动标签）、`Button`（胶囊形状 + 高 elevation 默认）、`Switch`（Material 大滑块）。基础容器仍可用 `Column`/`Row`/`Box`。
- 主题颜色走 `HanaTheme`（新增 overlayLight / overlayMedium）；圆角常数 3px、2px 与 0.5px hairline 在组件里写死为对应 token。
- 字体：标题 `FontFamily.Serif`；正文/UI 用系统 sans；不打包字体文件。

## 6. 圆角与表面：主页 vs coding（2026-12-26 记）

桌面端不是两套主题。coding 工作区的聊天卡在 `HanaChatPrimitives-*.css` 里被一条规则把圆角全部清零：

```css
:is([data-card-instance-id="card:code-chat"],
    [data-card-instance-id]:has([data-code-parallel-chat]),
    [data-square-corners]) {
  --radius-xs: 0; --radius-sm: 0; --radius-md: 0; --radius-lg: 0;
  --radius-input: 0; --radius-chat-surface: 0;
  --radius-chat-card: 0; --radius-chat-card-inner: 0;
}
```

- 主页会话不命中这条选择器，照主题 token 走。`styles.css` 根 token 是圆的（`--radius-input 6`、`--radius-chat-surface 16`、`--radius-card 8`、`--radius-chat-card 8`）；「新暖纸」`new-warm-paper.css` 把它们压成方的（`--radius-input 2`、`--radius-chat-surface 6`、`--radius-card 3`、`--radius-chat-card 4`，同第 1 节）。我们的 HanaTheme 抄的是新暖纸这组（方）。
- hana-go 的决定：手机端会话页对应主页（home 命名空间），归主题管，就按现在这版新暖纸（方，3/6）。coding 的 0 圆角是 code-chat 那个表面自己的事，不照搬。
- 以后真做 code 工作区 / code 命名空间会话时，再给那一个表面加同构开关：该表面把圆角 token 全部归 0（对应桌面的 `data-square-corners`），不影响其它页面。横屏/分屏布局另算。
- **coding 模式强制要求启用 shell 能力**：进入或使用 code 会话时，必须先保证 shell（`exec_command` / 终端）可用且已授权，不满足就不让进 / 明确提示。现状阻碍：手机容器里 bubblewrap 用不了（内核无 user namespaces），`exec_command` 报 `EXEC_COMMAND_EXIT_NONZERO`（见 `../04-handoff.md` 已知缺口），这条得先解。

## 7. 越界滑动：只许整体阻尼滑动，不许变形（2026-12-31 定）

- 任何可滑动页面，内容超出界限、又需要视觉提示超限时，**只允许整体元素带阻尼滑动**（rubber band：整体往下 / 往右挪一点再弹回），**不允许变形**（拉伸、挤压、缩放、弧变等）。
- 具体到 Android / Compose：Android 12+ 默认的 overscroll「stretch」效果就是把内容拉伸，属于变形，得关掉或换掉：`LazyColumn(overscrollEffect = null)`，或 `LocalOverscrollFactory provides null` 全局关（最省事，`Modifier.verticalScroll` 的重载不统一）。要视觉提示就自己写阻尼位移。
- 抽屉滑出、键盘弹起不算越界提示，不在此列。
