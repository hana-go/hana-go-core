# 交接说明

给下一个会话（code 模式）的第一屏。读完这一页就能开工。

**先读 `docs/05-rules.md`。** 2026-12-19 立的硬规矩（第 1 条已由 ADR-0010 解除）：不随意 commit（每次 commit 前子代理审查 + 全量隐私检查）；推送前合并多次 commit。

## 一句话状态

**M0、M1 达成；M2 在做。** 原生 Compose 宿主已完成会话列表 / 聊天 / 流式 / 思考与工具折叠 / 输入（S1）；首启初始化流程（ADR-0012）已在 x86_64 虚拟机测试台冷装跑通；show_card 卡片表面（S2）真机外壳位置与样式正确，**卡片内容区空白已定位并修复**（WebView 缺显式 layoutParams → 首帧视口高度 0），x86_64 VM 上内嵌 / 全屏卡片都能正常出内容，**2026-12-31 真机复验通过**（OPPO PEQM00，系统 WebView 103；BRE-AL80 / WebView 114 未复跑）。

## 当前进度

- **M1（完成）**：四条验收全过（`milestones/M1-shell.md`）。真机 BRE-AL80：首次解压 → PRoot → server → GeckoView `/mobile/` → 对话；前台服务、杀后台 21.8 s 恢复、息屏 30 分钟在线、上传图片（壳补了 `onFilePrompt` + content URI 转存）、workbench 查看。已知缺口：`bubblewrap` 用不了（内核无 user namespaces）、`node-pty` 未编。
- **S1 原生骨架（主体完成，真机验证过）**：Compose 入口、数据层 `HanaClient`（REST + WS）、消息流 `ChatController` + `ChatUi`。登录页与密码 cookie 已随 ADR-0012 退役，改用 loopback token（`Authorization: Bearer`）；卡片 WebView 用 `POST /api/web-auth/login {credential: token}` 换 cookie。
- **S1（完成，2026-12-31 真机验收）**：审批条（WS `content_block` 的 `session_confirmation` 挂条 → `POST /api/confirm/:id`；OPPO PEQM00 验过同意/拒绝两条路）、新建会话、附件上传（原生；选截图 → 模型读出了图）；断线重连 / `resume_stream` 代码 12-26 已落，真机未单独验。
- **初始化（ADR-0012，`design/onboarding.md`）**：欢迎 / 外观 / 身份 / 接模型 / 等待，页面与状态归壳。x86_64 VM 冷装已跑通（顺带修了 `saveUtilityModels` 多传 `utility_large` 的 400）；**arm64 真机尚未复跑**。
- **S2 卡片表面（VM 验通，2026-12-31 真机复验通过）**：系统 WebView 宿主页 + iframe（ADR-0015）；InlineCard / CardFullSurface 已落地，视觉按新暖纸 1:1 重绘（`HanaTheme.kt`、`HanaUi.kt`）。12-19 真机（BRE-AL80）卡片位置（tool_call 之后、助手回复之前）与外壳样式对，但**内容区空白**；12-20 在 x86_64 VM 复现并用 CDP 定位：卡片 iframe 的 DOM / 脚本 / 图片都正常，但宿主页 `html`/`body` 计算高度 0（`window.innerHeight` 正常），`body{overflow:hidden}` 把在流里的 iframe 整块裁掉；根因（由表现 + 社区同类问题一致推断，修复后实测吻合）是 Compose `AndroidView` 给 WebView 套 WRAP_CONTENT LayoutParams，Chromium 首帧视口高度按 0 算，把 `100%`/`vh` 焊死。修复：`HanaWebSurface` 建 WebView 时显式 `layoutParams = MATCH_PARENT×MATCH_PARENT`（`SurfaceUi.kt`）。VM 复验：内嵌卡片（图 / 标题 / 输入框 / 盖时间戳）与全屏 `CardFullSurface` 都正常。未验：`state.set` 交互、CookieManager 下卡内子资源、BRE-AL80（WebView 114）未复跑。详见 `06-surfaces.md`「S2 实施记录」。
- **x86_64 虚拟机测试台（ADR-0013）**：VirtualBox 7.2.6 `BlissOS15`（Android 12L / SDK 32，x86_64），`adb connect 127.0.0.1:5599`，`_lab\vm\`；冷启动脚本 `boot_bliss.ps1`（需 GRUB 编辑追加 ` nomodeset HWACCEL=0`，有效因子未拆解）、快照 `m1-x64-onboarded-20261219`。**GRUB 参数未持久化**（guest 无 root）。日常验证优先用它，真机 BRE-AL80 做发布前回归（USB 极易掉）。雷电 9 只能测 GeckoView 壳（内核对 uid≥10000 的进程拒绝 PTRACE_TRACEME）。操作细节（唤醒、截图、boot_bliss.ps1 的 cold / snapshot 两种模式）见 `milestones/M1-x64-vm.md`。**2026-12-20：GUI 窗口的宿主机鼠标进不去 guest**（点 Android 窗口 ▢ / 任务栏无反应；guest 里有 VirtualBox USB Tablet + mouse integration 设备），scrcpy 5.1 在这台 VM 上报 `Capture/encoding error` 编不出画面；目前只能 adb 代操作。
- **engine（hana-go-engine）**：仓已建（`c1826de`）。CI `build-rootfs.yml`（2027-01-01 改 `48507d0`，`workflow_dispatch` 输入 `hana_version`，`ubuntu-24.04-arm`）从官方 HanaAgent 安装包（Linux amd64 .deb）抽 server-app、装 linux-arm64 依赖后打 rootfs：1.6.74-beta 产物 run `53143020475`（1m42s，artifact 251.4 MB），已在真机（OPPO PEQM00，接在 1.5.118-beta 数据上）验证能起。旧的源码构建（0.450.0，run `50504404506`）已废弃（公开 main 停在 2026-10-11 的旧快照，data epoch 1）。**未替换 app release 上的 1.5.118-beta payload；每日定时未启。**

## 会话协议实测要点（1.5.118-beta，脚本 `_lab/probe_s1_*.mjs`，样本 `_lab/s1_ws_probe*.jsonl`）

- 鉴权（ADR-0012）：REST 一律 `Authorization: Bearer <server-info.json 的 token>`；表面 WebView 的 cookie 用 `POST /api/web-auth/login {credential: token}` 换。
- WS：`POST /api/ws-ticket {}` → `{ticket}`（10 分钟）→ `ws://127.0.0.1:PORT/ws?wsTicket=`；onOpen 发 `{"type":"ui_context_register","supported":true,"version":1}`。连接默认带 studio 级订阅，不需要显式 subscribe。
- 发消息：`{type:"prompt", sessionId, sessionPath, text, clientMessageId?}`；缺身份字段回 `{type:"error",code:"internal_contract",message:"session identity required"}`。
- 一轮事件顺序：`status{isStreaming:true}` → `session_list_status` → `session_user_message` → [`mood_start`/`mood_text{delta}`…/`mood_end`] → `thinking_start`/`thinking_delta`/`thinking_end` → `tool_start{id,name,args}` → `tool_end{id,name,success,error}` → `text_delta{delta}` → `stream_turn_end{assistantEntryId,userEntryId}` → …（一轮跨多个 modelStep，每个 step 一套；`streamId` 逐 step 可能变，`requestId` 不变）→ `status{isStreaming:false}` + `session_list_status` → `session_metadata_updated` / `session_title`。
- 历史：`GET /api/sessions/messages?path=&sessionId=` → `{messages[{id,entryId,role,content,displayText?,thinking,timestamp,toolCalls?}], blocks, todos, hasMore, sessionFiles, revision}`；assistant 的 `content` 带 `<mood>…</mood>` 前缀（展示要剥）；`toolCalls[] = {id,name,args,status,success,error}`。
- 容器里 `exec_command` 因无 bwrap 报 `EXEC_COMMAND_EXIT_NONZERO`（已知缺口），其他工具正常。
- 卡片协议（1.5.118 四段宿主脚本、包卡 PUT → `documentPath`、`afterIndex` 是页内下标）见 `06-surfaces.md` 附二与 S2 实施记录。

## 目录

```text
hana-go\                             容器，不是仓库
  hana-go.code-workspace              多仓库工作区
  _lab\                               实验产物（不入库）：截图、rootfs、prootx.c、探针工程、VM 镜像（隐私清理脚本的入库版是 `hana-go-engine/scripts/sanitize_payload.py`）
  hana-go-core\                       仓库 #1：文档（远端 github.com/hana-go/hana-go-core）
  hana-go-app\                        仓库 #2：Kotlin 壳（远端 github.com/hana-go/hana-go-app）
  hana-go-engine\                     仓库 #3：引擎构建（rootfs 脚本 + pipeline 文档，远端 github.com/hana-go/hana-go-engine；2026-12-19 建，CI 手动触发首跑绿、定时未启）
```

参考副本：工作区外的 `dsh-go`（只读参考，不要在它里面开发）。事实清单在 `00-facts.md`。

## 环境

- 系统：Windows 10.0.26200，pwsh 7.6；本机无 Docker、无 WSL。
- adb：Android SDK platform-tools（不在 PATH）。
- 真机：`BRE-AL80`，Android 12，arm64-v8a，1224x2700（override 1020x2250）；USB 极易掉，发布前回归用。容器 `/root/.hanako` 里已送入 `models.json` / `provider-catalog.json` / `model-catalog current.json`，`agents/hanako/config.yaml` 的 `models.chat` 设为 deepseek / deepseek-flash；`local-user-auth.json` 是测试口令（仅该手机容器，密码登录已退役）。
- VM：`127.0.0.1:5599`（见上）。
- GitHub：凭据在工作区外本地 secrets 目录的 `github_token.txt`（账号 ji-or-ji）；访问走本机 FastGithub，`curl` 已配 `--ssl-no-revoke`，`web_fetch` 读不了 GitHub，用 `curl`。组织 **`hana-go`**，公开仓库 `hana-go/hana-go-core`、`hana-go/hana-go-app`、`hana-go/hana-go-engine`，默认分支 `main`；CI：app 仓 `.github/workflows/build-apk.yml`（ubuntu-24.04 runner，从 release `v0.1.0-m1` 的 asset 取 `rootfs-arm64.payload` 再打 debug APK）；engine 仓 `.github/workflows/build-rootfs.yml`（ubuntu-24.04-arm，`workflow_dispatch`，从 openhanako 源码构建并打 rootfs）。
- 本地 `app/src/offline/assets/runtime/rootfs.payload` 现在是 arm64 的 1.5.118-beta 那份（355,964,878 B，gitignore，= `_lab\arm64\rootfs-arm64.payload`）。x86_64 切换要手改 `build.gradle.kts` 两行（abiFilters + geckoview 依赖）并换 payload，未做成 gradle 属性。
- 签名（2027-01-01 起固定发布密钥）：keystore 在 `%USERPROFILE%\.hanako\secrets\`（`hanago-release.jks` 与 `hanago-signing.txt`，PKCS12 / RSA 4096 / alias `hanago`，证书 SHA-256 `92:C7:CC:…:90:0D`），不入仓库，丢了就再也发不了能覆盖安装的更新，要备份；换机时两文件原样拷到新机同一位置。本机构建读仓库根 `keystore.properties`（gitignore），GitHub Actions 靠 secrets `HANAGO_KEYSTORE_BASE64` / `HANAGO_KEYSTORE_PASSWORD` / `HANAGO_KEY_ALIAS` / `HANAGO_KEY_PASSWORD`；workflow 打完包用 `apksigner` 校指纹。固定签名之前的包（到 `v0.4.0`）不能覆盖安装，需卸载重装。详见 `design/update.md` §1。Gitee Go 流水线没有签名密钥，产物只作编译验证。
- 版本：`versionName = 0.7.3-alpha-1.5.118-beta`（ADR-0014），`versionCode = 12`。
- 先行版：最新 `v0.7.3-alpha-1.5.118-beta`（GitHub prerelease，CI 自动出 offline / online 两个 APK + `.sha256`）；上一版 `v0.7.2` / `v0.7.1` / `v0.7.0`（引擎更新；0.7.1/0.7.2 修停引擎的两个坑）/ `v0.6.2` / `v0.6.0` / `v0.5.0`；发版按 `hana-go-app/RELEASING.md`（推 `v*` tag 触发 CI 自动出资产，release 正文与 `update.json` 的 notes 同取自 annotated tag message）。Gitee 镜像：main 与 tags 需用 gitee token 强推（Gitee 侧历史 SHA 与 GitHub 不同）。

## 未验证 / 已知缺口（当作假设）

- 后台存活：按 HOME 30 s、force-stop 重开 21.8 s、息屏 30 min（Dozing，充电中）都过；小时级后台、断电/省电极端场景未测。
- `node-pty` 1.1.0 无 linux 预编译，x64 与 arm64 都没编（启动不受影响）。
- `bubblewrap`：手机内核未开 user namespaces（`unshare(CLONE_NEWUSER)` = EINVAL），装了也用不了；`exec_command` 类工具失败。
- 真机 BRE-AL80 尚未复跑初始化流程；arm64 下除聊天与读目录工具外，卡片、文件、终端等能力未系统回归。
- S2 卡片内容区空白已在 x86_64 VM 定位并修复（见上），**2026-12-31 在 OPPO PEQM00 真机复验通过**（内嵌 + 全屏卡片均出内容）；剩 `state.set` 真卡交互、CookieManager 下卡内子资源未验。审批条、新建会话、附件上传已 12-31 真机验过。
- **2026-12-31 晚（OPPO PEQM00 / Android 13，借来的测试机）**：初始化 v2 从零跑通（Gitee 4 卷下载 356MB → 解压 → 引擎 → 主界面）；新增：新会话页（默认落地，头像 + 招呼 + agent 横条 + ◇ 记忆开 + 输入框）、抽屉式会话列表（ModalNavigationDrawer，300dp，圆角跟 `HanaRadiusDp`）、越界规则（`design/hana-style.md` §7：LazyColumn `overscrollEffect = null` + 根 `LocalOverscrollFactory provides null`；抽屉返回键只留 HanaApp 一个处理器，用 `!drawerState.isClosed`）。app `93392ab`，core `16892ff`。
- 首次启动通知权限需手动允许（Android 12 EMUI 弹框）。
- **系统深浅色切换会崩（2026-12-31 真机复现；2027-01-01 已修并真机复验）**：外观选「跟随系统」时，系统切深浅（`adb shell cmd uimode night yes/no`）→ Activity 被重建 → `MainActivity.onCreate` 又 `GeckoRuntime.create(this)` → `IllegalStateException: Only one GeckoRuntime instance is allowed`，应用退回桌面。OPPO PEQM00（Android 13）抓到。根因：`AndroidManifest.xml` 的 `configChanges` 没写 `uiMode`；GeckoRuntime 没做成进程单例。修法（2027-01-01）：`configChanges` 补成 `orientation|screenSize|smallestScreenSize|screenLayout|keyboardHidden|uiMode`（`density` 未加）；GeckoRuntime 收成进程级单例（`MainActivity.geckoRuntime()`，`onDestroy` 只 `session.close()`，不再 `runtime.shutdown()`）；顺带系统栏跟主题走（`applySystemBars` 在 `HanaRoot` 的 `SideEffect` 里随重组重设）。真机复验（OPPO PEQM00，2027-01-01）：跟随系统下 `cmd uimode night yes/no` 来回切，进程 pid 不变、无 AndroidRuntime 异常，主题与系统栏跟着变；横竖屏旋转也不重建（pid 不变）。

## 下一步（按顺序）

1. S2 真机复验：BRE-AL80 装修复版（回 arm64 构建：payload 换回 `_lab\arm64\rootfs-arm64.payload`、`abiFilters` + geckoview 依赖改回 arm64）跑一遍内嵌卡片 + 全屏卡片，并复验 CookieManager 下卡内子资源。
2. engine CI：0.450.0 源码构建产物回归不通（data epoch 1，旧快照，已被 `HANA_DATA_EPOCH_BLOCKED` 拦）→ CI 已改从官方安装包抽 server 树（`hana-go-engine/.github/workflows/build-rootfs.yml`，输入 `hana_version`），1.6.74-beta 产物真机起得来（1.5.118-beta 数据上升级、迁移 81→94、epoch 仍 3；见 `design/update.md` 进度与 `hana-go-engine/docs/pipeline.md`）。待：替换 app release 的 rootfs-arm64.payload、给 `build-rootfs.yml` 开 `schedule`。**2027-01-02 引擎更新已落码（0.7.0 起）**：壳 `EngineUpdate.kt`（关于页「引擎更新」栏，清单为 `hana-go-engine` main 的 `engine.json`，数据方案「搬出再放回」）；`build-rootfs.yml` 增 `publish` / `notes` 输入，发 GitHub release `v<hana_version>` 并写 `engine.json` 回 main。这两项 2027-01-02 已做（见下）。**2027-01-02 引擎发布链路收尾**：① app CI `build-apk.yml` 的 offline payload 改从 `hana-go/hana-go-engine` release 拉（`env.ENGINE_RELEASE_TAG=v1.6.74-beta`，带 `.sha256` 校验）；② `build-rootfs.yml` 开 `schedule`（每日北京时间 03:41，`resolve-upstream` 取上游 releases 第一条，本仓已有同 tag 则跳过，否则自动构建并写回 `engine.json`）；③ Gitea 3 卷镜像脚本 `hana-go-engine/scripts/mirror_gitea.py`（`GITEA_TOKEN=… python3 scripts/mirror_gitea.py --tag … --file …`）。**2027-01-02 真机验通**（OPPO PEQM00）：1.5.118 → 1.6.74 换入（缓存命中 → 校验 → 停引擎 → 换 rootfs → 重启，~30 秒，数据保留、版本对上，关于页「引擎已更新到 1.6.74-beta」）；Gitea 镜像 3 卷已传；0.7.1 / 0.7.2 / 0.7.3 修了停引擎的三个坑（读线程崩溃 / proot 对信号不响应 / 内核无 task children）。注意 1.6.74-beta 的 `/api/agents` 默认列表不含 subagent pool（Artisan / Explorer）是有意设计：它们不能领新会话（`assertCanCreateMainSession` 抛 409 `code_pool_primary_session_forbidden`），壳不用改（0.6.1 加过 `includeSubagentPool=1`，0.6.2 已回退）。
3. S1 尾巴：只剩断线重连 / `resume_stream` 的真机验证（审批条、新建会话、附件上传 2026-12-31 已验）。
4. 初始化：arm64 真机复跑；VM 的 GRUB 参数持久化；x86_64 切换做成 gradle 属性。另：流程已重画为 v2（2026-12-26，联网下载引擎 / 模式选择 / 权限两页 / 外观加液态玻璃，见 `design/onboarding.md`「v2 重画」与 ADR-0016）。**12-26 已开干并当日完成主体**：壳状态字段、模式页、外观→下载确认→模型→身份→权限→授权顺序、壳侧 provider 直连 `ProviderClient.kt`、Shell 暂存配置 `pendingSetup` + `SetupWriter.kt`、`EngineDownloader.kt`（sha256 校验；源顺序 2026-12-31 起改为 Gitee 分 4 卷 → hub.eventuath.com → GitHub）、下载触发时机（online 包不自动起引擎，确认/点「下载引擎」才起）、主界面空态 + `PendingEngineFinish`，均真机跑通。下一步：9 页导入助手（zip）、online APK 发布构建（不带 payload 的 flavor）、玻璃开关的真模糊（API 31+）。已落：外观玻璃开关（雷霆大圆角 + 半透明）也已完成并真机验过，详见 onboarding.md 末尾「进度」。
5. `node-pty`（arm64）编译；`bubblewrap` 用不了，只能等上游换沙盒实现。
6. arm64 下其它能力回归（卡片、文件、终端等）。
7. 其他设备接入（ADR-0017，2026-12-31 定方向，待排期）：模式选择页的「其他设备」从「敬请期待」改成真接入——官方设备配对拿设备密钥、扫码或手填地址，跳过本地引擎与引擎相关页；壳加 `appMode` / `remoteUrl` / `remoteKey`。

## 别做的事

- 不要 fork dsh-go 的 Flutter App（ADR-0008）；不要改桌面端 UI。
- 不要把 `node_modules` 或 `rootfs.payload` 提交进仓库（都已 gitignore）。产物走 Release 或 CI artifact。
- 不要在 dsh-go 参考副本里直接开发，它是上游只读镜像。
- 不要把本机 `models.json` 里的明文密钥提交进仓库或写进脚本。
- 不要给手机端承诺「完整」。M1 只保证能聊天、能看文件。
