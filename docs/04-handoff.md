# 交接说明

给下一个会话（code 模式）的第一屏。读完这一页就能开工。

**先读 `docs/05-rules.md`。** 2026-12-19 立的硬规矩（第 1 条已由 ADR-0010 解除）：不随意 commit（每次 commit 前子代理审查 + 全量隐私检查）；推送前合并多次 commit。

## 一句话状态

**M0 在雷电模拟器（x86_64）上达成**（`docs/milestones/M0-x64.md`）。**M1 已在真机上跑通（2026-12-19）**：华为 BRE-AL80（Android 12，arm64-v8a）装上 448.3 MB 的 debug APK（自带 arm64 rootfs + PRoot + Node + Hana server + GeckoView），首次解压 → PRoot → server → `/mobile/` → 登录 → DeepSeek Flash 一次真实往返（「1+1 equals 2.」；消息由 PC 上的 `bundle/cli.js` 经 adb forward 发到手机服务，手机页面同步显示问答），屏幕与日志证据在 `docs/milestones/M1-shell.md` 的 12-19 节与 `_lab/phone_final.png`。

12-06 的 `ptrace(TRACEME): Permission denied` 已查清：雷电 9 内核对 uid ≥ 10000（应用 uid 区间）的进程一律拒绝 `PTRACE_TRACEME`（9999 行，10000 及以上不行；SELinux/seccomp/caps 均无关），真机 app 进程里 TRACEME 正常。所以 PRoot 验证只能在真机上做，雷电不能再用来跑引擎。

12-19 下午又做了：前台服务（`HanaEngineService`，HOME 后 30 秒仍在线）；把 base tar 里两条硬链接展开成普通文件（Android 12 的 toybox tar 在 app 里建不了硬链接）；fresh install 重测（37 秒到 server-info）。剩下的：`bubblewrap` 用不了（手机内核 `unshare(CLONE_NEWUSER)` 返回 EINVAL，没开 user namespaces）、`node-pty` 未编。15:25 用户拔掉 USB 后用手机界面直接打字对话成功（自我介绍 + 「看看工作区」触发了 4 次思考・6 项操作，见 M1-shell）。真机 adb 路径 `C:\Android\sdk\platform-tools\adb.exe`（不在 PATH）。

12-19 傍晚：M1 验收第 2、3 条实测通过（force-stop 后重开 21.8 s 恢复；息屏 30 分钟 Dozing 仍 200，见 M1-shell 16:00 节）。16:40–17:00 第 4 条收尾：工作台文件查看通过（手机界面工作室列表→打开 md 预览）；上传图片查出壳里缺 GeckoView `PromptDelegate.onFilePrompt`，补上并把 content URI 转存成 `file://` 后通过（附件→系统选择器→图片进消息→DeepSeek Flash 看图回答，见 M1-shell 16:40 节）。M2 技术规划写完：`docs/06-surfaces.md`（原生宿主 + Web 表面，ADR-0011）+ 附录（S0 核实的插件桥协议）。S0 开工：手机实测 `POST /api/web-auth/login` → `PUT/GET /api/cards/:id` 正常；但 1.5.118-beta 的卡片文档比 main 分支丰富（4 段 host script、CSP 放行 base URL、更多消息名），笔记在 `_lab/s0_notes.md`，样本 `_lab/probe_card.html`。

12-19 17:12–17:27：S0 收尾（四段宿主脚本进 `06-surfaces.md` 附二；三项内核试验进「S0 实测」：GeckoView 1 会话 170 MB / 5 会话 250 MB，系统 WebView 1 页 ~205 MB 且能跑真卡片）。UI 框架选型定 **Jetpack Compose**，用 `_lab/composecheck` 实测过现工具链能编能跑（版本钉在 BOM 2026.06.01 + activity-compose 1.10.1，再新要 compileSdk 37 + AGP 9.1）。下一步 S1 原生骨架。

12-19 17:30–17:55：**S1 原生骨架开工，两步落地**。(1) Compose 入口：`hana-go-app` 加 `kotlin.plugin.compose` 2.4.21、`buildFeatures.compose=true`、BOM 2026.06.01 + `ui`/`foundation`/`material3`/`activity-compose:1.10.1`；`MainActivity` 转 `ComponentActivity` + `setContent`，`port == null` 显示 Compose 启动日志页，端口就绪后 `AndroidView` 嵌 GeckoView 开 `/mobile/`（文件选择器 / 落盘 / 轮询原样）。真机验证过，提交 `b3450c9`。(2) 会话数据层 `com.hanago.app.data`：`HanaClient`（OkHttp 4.12：密码登录 cookie → `GET /api/sessions` → `GET /api/sessions/messages` → `POST /api/ws-ticket` → WS `/ws?wsTicket=`，onOpen 自动发 `ui_context_register`；`sendPrompt` / `sendAbort`）+ `HanaEvent` 事件模型 + 解析单测 8 条 + 活体冒烟 1 条（`HANA_LIVE_TEST=1` 才跑，已过）。

**1.5.118-beta 会话协议实测结论**（adb forward 20143；脚本 `_lab/probe_s1_rest.mjs` / `probe_s1_ws.mjs` / `probe_s1_ws_tool.mjs`，原始样本 `_lab/s1_ws_probe*.jsonl`）：
- 登录：`POST /api/web-auth/login {username,password,clientKind:"mobile"}` → cookie `hana_session`、`hana_device`。**密码登录的 scope 没有 `sessions.create`**：`POST /api/sessions/new` 返回 403 `insufficient_capability`（新建会话这条路待解，当前只能往已有会话发消息）。
- WS：`POST /api/ws-ticket {}` → `{ticket}`（10 分钟）→ `ws://127.0.0.1:PORT/ws?wsTicket=`；onOpen 发 `{"type":"ui_context_register","supported":true,"version":1}`。连接默认带 studio 级订阅，**不需要显式 subscribe**，本 studio 的会话事件都会下发。
- 发消息：`{type:"prompt", sessionId, sessionPath, text, clientMessageId?}`；身份字段缺了回 `{type:"error",code:"internal_contract",message:"session identity required"}`。
- 一轮事件实测顺序：`status{isStreaming:true}` → `session_list_status` → `session_user_message{message.text,inputId,timestamp}` → [`mood_start`/`mood_text{delta}`…/`mood_end`] → `thinking_start`/`thinking_delta{delta}`/`thinking_end` → `tool_start{id,name,args}` → `tool_end{id,name,success,error}` → `text_delta{delta}` → `stream_turn_end{assistantEntryId,userEntryId}` → …。**一轮跨多个 modelStep，每个 step 一套 thinking/tool/text/turn_end**；`streamId` 逐 step 可能变（`requestId` 不变）；最后是 `status{isStreaming:false}` + `session_list_status`，再跟 `session_metadata_updated` / `session_title`。
- 历史：`GET /api/sessions/messages?path=&sessionId=` → `{messages[{id,entryId,role,content,displayText?,thinking,timestamp,toolCalls?}], blocks, todos, hasMore, sessionFiles, revision}`。assistant 的 `content` 带 `<mood>…</mood>` 前缀（展示要剥）；`toolCalls[] = {id,name,args,status,success,error}`。
- 已知：容器里 `exec_command` 因无 bwrap 报 `EXEC_COMMAND_EXIT_NONZERO`（M1 已知缺口），`ls` 等其他工具正常。

12-19 17:55–18:00：**S1 第 3 步完成（原生消息流）**。真机实测全链路（不触发审批的工具轮；审批条仍未做）：登录页（密码输入）→ 会话列表（标题/条数/时间/连接点、「网页版」入口退回 GeckoView 整页）→ 聊天页（LazyColumn，用户气泡 / 助手文本 / 思考折叠可展开 / 工具块可展开显示 args 与 error）→ 输入框发消息 → 实时流式（气泡即时出现、「正在回复…」、工具块转完成）→ 整轮结束后拉服务器历史替换本地流式积累。截图 `_lab/s1_ui_list.jpg`、`s1_ui_chat.jpg`、`s1_ui_stream1.jpg`、`s1_ui_stream2.jpg`、`s1_ui_fold.jpg`。代码：`ChatController.kt`（状态机 + 事件归并 + 历史映射）、`ChatUi.kt`（Compose 界面 + `PrefsCookiePersistence`），`HanaClient` 加 `CookiePersistence`（登录 cookie 落 SharedPreferences；同进程第二个 client 复用已由活体测试验证，真机杀进程重开免登待复验）、`windowSoftInputMode=adjustResize`。单测：ChatControllerTest 4 条 + 解析 9 条 + 活体 2 条（含 cookie 落盘验证）。

真机踩到的坑：华为 EMUI 在密码框获得焦点/输入期间整个窗口禁止截屏（`screencap` 输出 0 字节，uiautomator dump 仍可用，离开登录页即恢复）——自动化验证登录页要看 uiautomator dump，不要靠截图。
**S1 剩余（未做）**：审批条（原生审批 UI，还没有模拟审批的样本事件）；断线重连 / `resume_stream`（刷新后接上正在进行的流）；「新建会话」被 403 堵住（密码登录无 sessions.create）；附件上传仍只能走「网页版」。

12-19 18:10–18:35：**S2 卡片表面首批代码落地（真机待验）+ 原生界面按「新暖纸」1:1 重绘**。要点：表面用系统 WebView（桌面同 Chromium 内核，S0 已验）；`messages.blocks[]` 的包卡（packageRef）PUT 拿 documentPath；宿主页 assets/surface_host.html + bridge token；InlineCard/CardFullSurface；afterIndex 是**页内下标**不是消息 id；能力字要返回字符串；initialState 注入宿主 localState。详见 `06-surfaces.md`「S2 实施记录」。审查发现的 M1–M5 已修，编译 + 单测 5/10 过。

12-19 19:03：**S2 真机部分验证，然后暂停（转去做初始化）**。真机实测（BRE-AL80）：「新暖纸」会话列表/聊天页渲染正常（截图 `_lab/s2_list.jpg`、`_lab/s2_chat.jpg`）；重装重启后免登验证通过；`收到明白` 会话里 show_card 卡片出现在正确位置（tool_call 之后、助手回复之前），卡底/发丝边/4px 圆角/柔影/右侧展开钮都对，**但卡片内容区空白**。logcat：iframe 的 load 事件已触发、宿主页与卡片文档均 200（唯一 403 是浏览器自讨的 /favicon.ico）；本地 Chrome 用同一宿主页 + 卡片文件能正常渲染（伪图占位、标题、正文可见），所以问题在 Android WebView 侧（疑似 sandbox iframe 渲染或消息桥/尺寸）。已加诊断并构建 APK（未安装）：debug 包 `WebView.setWebContentsDebuggingEnabled(true)` 可用 CDP 看 iframe 内部；宿主页上报 iframe rect / window 尺寸 / dpr / 收到的每一条卡片消息，宿主页 `window.onerror` 也回传。另：USB 掉线极频繁（上线几分钟即消失），是这轮验证停滞的主因。

**季决定（19:03）：先停下 1:1 复刻界面，转去做「初始化」（M1 遗留：全新安装的初始密码 / 模型配置，原打算放新外壳做）；保存工作后新开会话继续。** 下一步建议：先读 `docs/04-handoff.md` 本段 + `docs/06-surfaces.md`「S2 实施记录」，初始化定义看 `04-handoff.md` 前面 M1 验收第 1 条与 `milestones/M1-shell.md`。

12-19 19:10–19:30：**初始化定案 + 骨架落地（ADR-0012，`docs/design/onboarding.md`）**。方案：前端接管（壳 = 桌面客户端的位置），状态归壳，loopback token 鉴权（不再是密码/cookie）。真机还没验证（BRE-AL80 没插线）。

- 鉴权：`HanaClient(baseUrl, token)` 去掉 password login / cookie 持久化，REST 一律 `Authorization: Bearer <token>`；卡片 WebView 靠 `POST /api/web-auth/login {credential: token}` 换 `hana_session` cookie。`ChatController` 的 `Phase.Login` 退役（改 `Failed` + 重试），`ChatUi` 删登录页、「网页版」入口暂时隐去（无密码后 `/mobile/` 登录页走不通）。
- 流程：`InitFlow`（`InitUi.kt`）+ `InitPrefs`（`welcome_seen` / `pending_welcome` / `setup_step` / `key_skipped` / `theme_mode`）；`EngineHost` 新增 `phase`（INSTALLING/STARTING/READY/ERROR）、`installProgress`、`freshInstall`；`RuntimeInstaller` 加了拷贝 + tar 解包进度（gzip ISIZE 估算）。页面：欢迎（仅全新安装）→ 外观（新暖纸/青夜/跟随系统，`HanaTheme` 改 state 驱动）→ 身份（称呼/助手名/记忆 + locale）→ 接模型（预设 + 自定义 → test → fetch-models → 写 agent config / preferences models）→ 等待/收尾（`POST /api/preferences/setup-complete`）。
- 门禁（InitFlow 内）：`setupComplete` 在 `preferences.json` → 首页；断点 `setup_step` → 回那页；没完成没断点 → 有 `models.chat` 就补记完成（旧安装升级即走这条）→ 首页，没有 → 接模型页。新装首次解压时 `pendingWelcome` 置位，欢迎页只出现一次。
- 验证：`compileDebugKotlin` 与 `testDebugUnitTest` 通过（JDK17，`JAVA_HOME=D:\path\Java\JDK17`）。**未做真机验证**：token 能否读到、`web-auth/login {credential}` 能否换 cookie、`PUT /api/agents/:id/config` / `providers/test` / `fetch-models` / `setup-complete` 的实际响应、全新安装全流程。`HanaClientLiveTest` 改读 `HANA_LIVE_TOKEN`（旧密码方式删了）。
- S2 卡片内容空白的诊断 APK 改动还在（未提交的 `SurfaceUi` 诊断日志那笔已在 `2d75919`）；这条尾巴仍在队列里。

12-19 19:28–21:20：**x86_64 虚拟机测试台搭起来，全链路跑通**（详录 `docs/milestones/M1-x64-vm.md`）。

- VM：VirtualBox 7.2.6 `BlissOS15`（6 GB / 4 vCPU / VMSVGA / NAT，`adb,tcp,,5599,,5555`；VDI 16 GB `_lab\vm\BlissOS15\`），镜像 BlissOS 15.9.2 FOSS（Android 12L，x86_64，sha256 `686d53f5…9739b`），PCL2 下的。`adb connect 127.0.0.1:5599`，设备 model=VirtualBox，Android 12L（SDK 32）/ x86_64，`ro.debuggable=0`（无 root）。
- **开机坑**：VMSVGA 下默认 GRUB 项卡内核日志；实测能进系统的组合是「PC-Mode (Default) w/ FFMPEG」项 + 行尾追加 ` nomodeset HWACCEL=0`（参数相同的 ISO「Vbox/VMWare - No HW Acceleration」项会卡，单加 nomodeset 也卡；有效因子未拆解）。参数尚未写进 grub.cfg（guest 无 root、Alt+F1 控制台不是 shell）。绕过：`_lab\vm\boot_bliss.ps1 -Mode cold`（reset→轮询截图等菜单→`e`→linux 行尾追加→Ctrl+X）或 `-Mode snapshot`（从快照 `m1-x64-onboarded-20261219` 恢复）。VM 现在 headless 跑；屏幕会休眠（`mWakefulness=Asleep` 时截图全黑，`adb shell input keyevent 224` 唤醒，`input swipe 512 620 512 150` 解锁）。
- **ptrace 探针（x86_64）**：app uid 10257、Seccomp 2 → `TRACEME ok, exit=0`；`unshare(CLONE_NEWUSER)` EINVAL。PRoot 在 Android-x86 上可用（雷电的 uid≥10000 拒绝在这里不存在）；bubblewrap 仍用不了。
- **x86_64 构建**（本地改动，未提交）：`app/build.gradle.kts` 改 `abiFilters += "x86_64"` + `geckoview-x86_64:143.0.20250908174027`；`assets/runtime/rootfs.payload` 换成 `_lab\x64\rootfs-x64.payload`（arm64 原件备份 `_lab\arm64\rootfs-arm64.payload`）。APK 466,615,393 B，装进 VM 成功。**回 arm64 就把这两行改回去、payload 换回**。
- **「初始化」流程首次跑通**（VM 里的原生 Android-x86；19:10–19:30 落地的那笔此前只过编译与单测；arm64 真机尚未实跑）：欢迎→外观（浅色）→身份（称呼 `ji`，助手名默认 Hanako）→接模型（DeepSeek 预设，测试连接拉到 deepseek-flash / deepseek-v4-pro，选 deepseek-flash）→等待→会话列表→发 `In one short sentence, what is 1 plus 1?` → 流式回「1 加 1 等于 2。」。截图 `_lab\vm\shots\x0.png`、`x7.png`。
- **抓到一个真 bug 并修了**：`HanaClient.saveUtilityModels` 还在发 `utility_large`，1.5.118-beta 回 400 `shared model utility_large is no longer supported; set utility instead`（模型页红字）。改成只发 `utility`（`hana-go-app/app/src/main/kotlin/com/hanago/app/data/HanaClient.kt`）。
- 重启后 `setupComplete` 保留、app 重新拉引擎（约 2 分钟到 server-info，已解压情况下），会话列表「已连接」，旧会话标题变成 `One plus one equals two`（`_lab\vm\shots\after_reboot_app3.png`）。
- **未做**：把 nomodeset 写进 grub.cfg（需 guest root：挂 VDI 到 LinuxMint223 改，或 live CD root）；x86_64 切换做成 gradle 属性；S2 卡片空白/审批条等回归还没在 VM 上做。
- 工作树现状：`hana-go-app` 的 `build.gradle.kts` x86_64 切换只当临时改动用过，已改回 arm64（不进提交）；`HanaClient.kt` 的 utility_large 修复进本次提交。`assets/runtime/rootfs.payload` 是 gitignore 的本地文件，现在还是 x64 那份，回 arm64 构建记得换回 `_lab\arm64\rootfs-arm64.payload`。

## 目录

```text
D:\project\software\hana-go\          容器，不是仓库
  hana-go.code-workspace              多仓库工作区
  _lab\                               实验产物（不入库）：截图、deb、rootfs、prootx.c、clean_payload.py
  _lab\arm64\                         arm64 原料与脚本：build_rootfs_arm64.py、hana-server（arm64 node_modules）
  _lab\ptraceprobe\                    ptrace 探针 APK（真机测 TRACEME）
  hana-go-core\                       仓库 #1（本仓库）：文档（远端 github.com/hana-go/hana-go-core）
  hana-go-app\                        仓库 #2：Kotlin 壳（远端 github.com/hana-go/hana-go-app）
```

参考副本：`D:\Hanako-workspace\dsh-go`（dsh-go 的 sparse clone，目前只有根文件，sparse 未展开）。它是只读参考，不要在它里面开发。

## 已确认的事实

- dsh-go 用 Flutter + Kotlin，引擎跑在 PRoot Ubuntu 24.04 里，通过 `127.0.0.1:3080` 与 App 通信。
- Hana server 是独立 Node 进程（Hono + ws），本机 LAN 模式监听 `0.0.0.0:42527`。
- Hana 的 `/mobile/` PWA 可用，本机实测 200。
- Hana 要求 Node `>=24.12 <25`。
- 原生模块 6 处：jieba / anydoc / sharp / pi-coding-agent 包内件 / better-sqlite3 / node-pty。前四个（含 better-sqlite3 预编译）有 linux-arm64 预编译；node-pty 无（未编）。
- dsh-go AGPL-3.0；Hana Apache-2.0。
- 本机无 Docker、无 WSL。
- GeckoView 143（x86_64）可加载 PWA；161 需要 compileSdk 36，目前做不了（AGP 8.7.3 上限 35）。
- 雷电 9 的 App 侧：targetSdk 28，jniLibs 开 `useLegacyPackaging`，proot 伪装成 `libproot.so` 放 jniLibs，wrapper 是自编的 `libprootx.so`（`tools/prootx.c`）。
- 雷电 9 内核对 uid ≥ 10000 的进程拒绝 `PTRACE_TRACEME`（实测边界 9999 → 10000）；真机（BRE-AL80，Android 12，untrusted_app_27，Seccomp 2）TRACEME ok。
- 真机产物：GeckoView `geckoview-arm64-v8a:143.0.20250908174027`，`ndk.abiFilters += "arm64-v8a"`；arm64 PRoot = Termux 5.1.107.105 aarch64；arm64 hana-server = 同一 1.5.118-beta + `npm ci --os=linux --cpu=arm64 --libc=glibc` + better-sqlite3 `node-v137-linux-arm64` 预编译；node-pty 未编。
- 手机 rootfs 的 `/root/.hanako` 里已送入本机的 models.json / provider-catalog.json / model-catalog current.json，`agents/hanako/config.yaml` 的 `models.chat` 设为 deepseek / deepseek-flash；local-user-auth.json 用测试密码 `hana-go`（同 M0，仅该手机容器）。

## 未验证 / 已知缺口（当作假设）

- 后台存活：前台服务已做，按 HOME 30 秒在线；force-stop 后重开 21.8 s 恢复；息屏 30 分钟（Dozing、未加 Doze 白名单、充电中）仍 200（见 `M1-shell.md` 16:00 节）。未测：小时级后台、断电/省电极端场景。
- `node-pty` 1.1.0 没有 linux 预编译；x64 与 arm64 都没编（启动不受影响）。
- `bubblewrap`：真机内核未开 user namespaces（`unshare(CLONE_NEWUSER)` = EINVAL），装了也用不了；agent 的 exec_command 类工具会失败。
- 聊天输入框：手指正常（15:25 截图）；`adb shell input tap` 不聚焦只影响自动化输入。
- arm64 下除了聊天与读目录工具（15:25 截图）外，卡片、文件、终端等能力没系统回归过。
- ~~上传图片与 workbench 未测~~ 12-19 16:40–17:00 已测（M1 验收第 4 条完成，见 M1-shell）。
- ~~S0 待做：1.5.118 卡片 HTML 的四段宿主脚本未通读；GeckoView 多 Session 内存、WebView 带 cookie 访问 127.0.0.1 动态端口、加载一张真卡片三项真机试验未做。~~ 12-19 17:00–17:18 全部做完：四段脚本通读入 `06-surfaces.md` 附二；三项试验（探针 app `_lab/surfprobe`）入「S0 实测」。S0 完成。
- 首次启动通知权限要手动允许（Android 12 EMUI 弹框）。

## 下一步（按顺序）

0. ~~最小壳（12-05）~~、~~PRoot 进壳 + arm64 真机（12-19）~~、~~前台服务（12-19 下午）~~、~~杀后台恢复与息屏 30 分钟（12-19 16:00）~~ 已完成。
1. ~~首次解压进度提示~~；~~上传图片与 workbench 回归~~ 已完成 16:40–17:00（工作台文件查看通过；上传图片修了壳的文件选择器）。只剩首次解压进度提示。
2. ~~S0~~ 已完成（见 `06-surfaces.md` 附二与「S0 实测」）。UI 框架已定：**Jetpack Compose**（`06-surfaces.md`「8. UI 框架选型」：BOM 2026.06.01 + activity-compose 1.10.1 + kotlin.plugin.compose 2.4.21，实测工程 `_lab/composecheck`，真机渲染过）。**S1 主体完成**：Compose 入口（`b3450c9`）、会话数据层 `HanaClient`（`ca7176c`）、原生消息流（登录/会话列表/聊天/流式/思考与工具折叠/输入框）已完成并真机验证。S1 尾巴（审批条、断线重连、新建会话限制、附件）见上面 12-19 17:55–18:00 段；M2 下一步是 **S2 表面容器 v1**（`SurfaceHost` + `WebSurface`，InlineCard / FullSurface，插件表面最小桥）。
3. node-pty（arm64）编译；bubblewrap 已确认用不了，只能等前端/服务端换沙盒实现。
4. arm64 下其它能力回归（卡片、文件、终端等）。

## 最新提交

- `hana-go-core`：`b0f4289` S0 表面桥协议附录 → `85fc650` M1 实测入档 → `f567684` M2 规划（06-surfaces.md、ADR-0011）→ `ccca964` roadmap 同步 → `c3c96af` 上云 → `a1a9e60` 交接更新 → `a7591a8` M1 第 4 条收尾（workbench 与上传图片）→ `4a5d5c8` S0 收尾（四段宿主脚本文档 + 三项内核试验实测）→ `5af057e` UI 选型定 Jetpack Compose → `fb26cb5` 交接（S1 数据层 + 1.5.118 协议）→ 本笔（S1 原生消息流实跋与审查修补记录）。
- `hana-go-app`：`7e6eb8a` CI 改用 runner 自带 SDK（build-apk 已跑绿，artifact 427 MB）→ `f3f29c9` 壳补 GeckoView 文件选择器（onFilePrompt + content URI 转存 file://）→ `b3450c9` S1 引入 Jetpack Compose 与启动/Web 组合树 → `ca7176c` 会话数据层（HanaClient + HanaEvent + 单测）→ 本笔 S1 原生消息流（ChatController + ChatUi + cookie 落盘）。
- 两仓 `main` 与 origin 同步，工作区干净。

## 环境

- 系统：Windows 10.0.26200，pwsh 7.6
- 工作目录：`D:\project\software\hana-go`
- adb：`C:\Android\sdk\platform-tools\adb.exe`（不在 PATH）
- 真机：`BRE-AL80`，Android 12，arm64-v8a，1224x2700（override 1020x2250）。发布前回归用（USB 极易掉）。
- x86_64 虚拟机测试台：VirtualBox 7.2.6 `BlissOS15`（Android 12L / SDK 32，x86_64，`adb connect 127.0.0.1:5599`），`_lab\vm\`，启动脚本 `boot_bliss.ps1`、快照 `m1-x64-onboarded-20261219`。日常验证优先用它（见 `milestones/M1-x64-vm.md`）。
- 雷电模拟器 9：Android 9 / x86_64。只能用来测 GeckoView 壳（PRoot 被内核准封，见 M1-shell 12-19 节）。
- GitHub 凭据：工作区外本地 secrets 目录里的 `github_token.txt`（账号 ji-or-ji）
- GitHub 访问需走本机 FastGithub，curl 已配置 `--ssl-no-revoke`；`web_fetch` 读不了 GitHub，用 `curl`
- GitHub 组织：**`hana-go`**（2026-12-19 建）。公开仓库：`hana-go/hana-go-core`、`hana-go/hana-go-app`；默认分支 `main`。CI：app 仓库 `.github/workflows/build-apk.yml`（ubuntu-24.04 runner；从 release `v0.1.0-m1` 的 asset 取 `rootfs-arm64.payload` 再打 debug APK）

## 别做的事

- 不要先改 Flutter 前端。引擎没跑通之前，前端改动全是猜测。
- **不要 fork dsh-go 的 Flutter App**（ADR-0008）。只借它的 runtime 资产与思路，壳自己写。
- ~~不要在能独立运行之前推云端。~~ 判据已达成，第一条限制由 ADR-0010 解除（组织与远端已建，CI 已加）。
- 不要把 `node_modules` 或 `rootfs.payload` 提交进仓库（都已 gitignore）。产物走 Release 或 CI artifact。
- 不要给手机端承诺「完整」。M1 只保证能聊天、能看文件。
- 不要在 dsh-go 参考副本里直接开发，它是上游只读镜像。
- 不要把本机 `models.json` 里的明文密钥提交进仓库或写进脚本。
