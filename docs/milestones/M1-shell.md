# M1-shell：第一个可安装的壳

日期：2026-12-05
结论：**纯 Kotlin + GeckoView 的最小壳已经在雷电模拟器里跑通完整链路**：安装、加载 `/mobile/`、登录、发消息、收到回复。APK 192.8 MB，不含 PRoot 与 Hana server，引擎仍由 adb 在后台运行。

## 为什么是 GeckoView

见 ADR-0008。一句话：系统 WebView 的版本不可控，Android 9 上实测是 Chrome 91，直接崩；GeckoView 把内核打进 APK，行为可预测。

## 工程

| 项 | 值 |
|---|---|
| 目录 | `D:\project\software\hana-go\hana-go-app`（独立仓库） |
| 语言 | Kotlin |
| AGP | 8.7.3 |
| Gradle | 8.9 |
| compileSdk / targetSdk | 35 / 35（12-06 起 targetSdk 改为 28）|
| minSdk | 26 |
| 内核 | `org.mozilla.geckoview:geckoview-x86_64:143.0.20250908174027`（12-19 起换成 `geckoview-arm64-v8a`） |
| 仓库 | `https://maven.mozilla.org/maven2/` |

结构极简：一个 `MainActivity`，`GeckoRuntime` + `GeckoSession` + 全屏 `GeckoView`，加载固定地址 `http://127.0.0.1:39196/mobile/`。

## 版本选择的坑

最初用 GeckoView 161（2026-11-30 最新版），构建失败：

```
Dependency 'androidx.media3:media3-common:1.11.1' requires libraries and applications
that depend on it to compile against version 36 or later of the Android APIs.
:app is currently compiled against android-35.
```

161 的依赖树里带 `androidx.media3` 1.11.x，要求 compileSdk 36。本机 SDK 只有 android-35，AGP 8.7.3 上限也是 35。要么装 android-36 并连升 AGP 与 Gradle，要么降 GeckoView。

选了降版本：**143**（2025-09）。它依赖老 exoplayer2，不碰 media3，compileSdk 35 直接够用，AAR 84.6 MB（比 161 小约 10 MB）。PWA 需要的 `Object.hasOwn`（2021）、`findLast`（2022）在 143 里早已支持。

以后要跟 161，再补 android-36 + AGP 8.13 + Gradle 8.13 那条链路，不会白做。

## 构建与体积

| 指标 | 实测 |
|---|---|
| 首次构建 | 8 分 38 秒（含 84.6 MB AAR 下载） |
| 增量构建 | 待测 |
| APK | 192.8 MB（x86_64 单架构 debug） |
| 安装 | `adb install -r` 成功 |
| 启动到页面可见 | 约 2 秒 |

## 实测链路

1. `adb install -r app-debug.apk` 成功
2. `am start -n com.hanago.app/.MainActivity` 后 GeckoView 初始化，日志出现 `GeckoRuntime: Lifecycle: onStart`
3. 页面渲染出「手机访问 Hana」登录页，全屏，无浏览器外壳
4. 用 `Local User / hana-go` 登录成功，进入主界面
5. 发 `hello there`，Hanako 回复「嗨。今天想干点什么，还是就随便聊聊?」

截图：`_lab/shell-screen.png`（登录页）、`_lab/shell-chat.png`（主界面）、`_lab/shell-reply.png`（对话）。

## 12-05 时还没做的（12-06 的部分见下节）

- **PRoot 与 Hana server 没进 APK**。当时依赖 adb 在后台跑的引擎（端口 39196 硬编码）。
- **端口是写死的**。
- **没有前台服务**。切后台会被系统冻结。
- **首次启动没有解压逻辑**。
- **arm64 没构建**。目前只有 `geckoview-x86_64`。
- 登录页的明文 HTTP 提示说明服务端把 loopback 视为可信连接，这一点在真机上也成立。

## 2026-12-06 续：引擎进壳（进行中，卡在 ptrace）

目标：把 PRoot、Ubuntu rootfs、Hana server 一起塞进 APK，断开 adb 也能自己起引擎。对应 M1 验收的「首次安装后自动解压并启动引擎，无手工步骤」。

### 落了哪些代码（`hana-go-app`）

- `app/src/main/assets/runtime/rootfs.payload`（约 358 MB，gzip tar，顶层 `ubuntu/`）：Ubuntu 24.04 + Node 24.23（`/opt/node`）+ Hana server 1.5.118-beta（`/opt/hana-server`）。不能叫 `.tar.gz`，aapt2 会把 `.gz` 当预压缩资源改名。
- `RuntimeInstaller.kt`：首次启动把 asset 拷到 cache，用 `/system/bin/tar -xzf` 解到 `files/runtime/ubuntu` 再改名 `rootfs`，解完写 `files/runtime/rootfs.ready` 标记。写死 `etc/resolv.conf`（223.5.5.5 / 119.29.29.29）。
- `ProotLauncher.kt`：从 `nativeLibraryDir` 起 `libprootx.so` → `libproot.so`（Termux proot 5.1.107.104 x86_64）→ `/usr/bin/env ... /bin/sh -c 'cd /opt/hana-server && exec /opt/node/bin/node bootstrap.js'`。参数：`--kill-on-exit --link2symlink --sysvipc -L -0 --rootfs=... --cwd=/root`，绑 `/dev /proc /sys /system`。环境：`PROOT_LOADER`、`PROOT_TMP_DIR`、`PROOT_L2S_DIR`、`LD_LIBRARY_PATH`（启动时把 `libtalloc.so` 改名拷成 `filesDir/native-libs/libtalloc.so.2`，`libandroid-shmem.so` 也拷一份同名副本）。stdout 里读 `ready: port=` 后通知主线程。
- `MainActivity.kt`：启动就 `boot()`，全部日志打在屏幕上；`onReady` 后才显示 GeckoView 并加载 `http://127.0.0.1:<port>/mobile/`。
- `app/build.gradle.kts`：`targetSdk` 35 → 28（跟 dsh-go 一样，怕 Android 10+ 的 seccomp 拦 ptrace）；`jniLibs.useLegacyPackaging = true`，让 so 解压到 nativeLibraryDir（proot 只能从这里 exec）。
- `jniLibs/x86_64/`：`libproot.so`、`libproot-loader.so`（Termux proot 包）、`libtalloc.so`、`libandroid-shmem.so`（Termux 依赖）、`libprootx.so`（自编 wrapper，源码 `_lab/prootx.c`：`PR_SET_DUMPABLE=1` + `PR_SET_PTRACER(-1)` 后 execv proot）。

### 实测到哪一步（12-06 11:07，`_lab/boot12.png`）

1. 解压成功：`[install] 完成`（toybox tar 退出码 1 是改不了属主，判据用关键文件存在）。
2. `[proot] 启动` 后立刻失败：

```
proot error: ptrace(TRACEME): Permission denied
proot error: execve("/usr/bin/env"): Permission denied
[proot] 退出 code=1
```

未解决。后续排查方向：对照 dsh-go 的 PRoot 调用与它的 proot 二进制（是否静态、是否带 loader）；核对雷电 9 上 App 进程的 seccomp/domain（`targetSdk 28` 是否已经生效）；wrapper 是否真的执行到了（logcat 里 `prctl` 有没有失败）。M0 在模拟器 adb shell 里跑的是 PRoot 5.3.0 静态版，直接能用，和 App 内这套 5.1.107.104+loader 不是同一个东西。

### 体积

带 rootfs 的 debug APK 548.7 MB（`app/build/outputs/apk/debug/app-debug.apk`，12-06 11:06 构建）。

## 2026-12-19：卡点查清（雷电模拟器内核）＋ arm64 真机跑通

### 雷电 9 的卡点是模拟器内核的 uid 封锁

用 NDK 编了个 8 KB 的 C 探针直接调 `PTRACE_TRACEME`（`_lab/ptrace_test.c`），雷电 9 上：

- shell uid 2000 成功；run-as 到 app uid 10059 → EPERM。PRoot 5.1.107 与 M0 的 5.3.0 静态版都一样。
- 两边 SELinux 都是 Permissive（`enforce=0`），`Seccomp: 0`，capability 全 0，同一个 SELinux 域。
- 用 root 逐点降 uid：9999 成功；10000、10100、20000、99000、65534 全部 EPERM；1000、2000 成功。上下文停在 `u:r:su:s0` 也还是这样。
- 分界线就是 `AID_APP_START = 10000`。不是 proot 版本、不是 wrapper、不是 SELinux/seccomp/cap。雷电 9 的定制内核对 uid ≥ 10000 的进程拒绝 `PTRACE_TRACEME`。

对照：同一探针做成 arm64 JNI（`_lab/ptraceprobe/`）装到华为 BRE-AL80 上，app uid 10240、`untrusted_app_27`、`Seccomp: 2` → **TRACEME ok**。真机 app 进程里 PRoot 可跑。

### arm64 产物

| 项 | 值 |
|---|---|
| 设备 | 华为 BRE-AL80，Android 12，arm64-v8a，1224x2700 |
| rootfs | ubuntu-base-24.04.3-base-arm64（清华镜像） |
| Node | v24.23.0 linux-arm64（sha256 对过 SHASUMS） |
| PRoot | Termux proot 5.1.107.105 aarch64（+ loader、libtalloc 2.5.0、libandroid-shmem 0.7） |
| hana-server | 同一份 1.5.118-beta 包，`npm ci --omit=dev --ignore-scripts --os=linux --cpu=arm64 --libc=glibc`；jieba/sharp/anydoc 拿 arm64 预编译，better-sqlite3 用 GitHub release 的 `node-v137-linux-arm64` 预编译；node-pty 未编 |
| rootfs 打包 | `_lab/arm64/build_rootfs_arm64.py`，流式复制保留权限/uid，末尾附加 `resolv.conf` 与 `.verified`；354.6 MB gz |
| jniLibs/arm64-v8a | libproot.so 295928、libproot-loader.so 18136、libtalloc.so 33592、libandroid-shmem.so 14432、libprootx.so 6536（NDK aarch64-linux-android26 编的） |
| Gradle | `geckoview-arm64-v8a:143.0.20250908174027`，`ndk.abiFilters += "arm64-v8a"`（x86_64 的 jniLibs 留在仓里） |
| APK | debug 446.9 MB |

### 真机实测（14:41–14:53）

1. `adb install -r` 成功；首次启动复制 asset → toybox tar 解压（有两条 `can't link ... Permission denied` 的硬链接，perl/gunzip，无碍）→ `[install] 完成`。耗时约 1 分钟量级。
2. PRoot 启动，`/opt/node/bin/node bootstrap.js`（arch=arm64）→ Hana server ready，端口 37244。
3. GeckoView 加载 `http://127.0.0.1:37244/mobile/` → 登录页。
4. server 首启生成 `users.json`（Local User）但没设置密码。用 `_lab/make_local_auth.js` 按 `local-user-auth.json` 的格式（scrypt-sha256，N=16384 r=8 p=1，64 字节）写一条凭据（测试密码同 M0 的 `hana-go`，只在该手机容器里），经 `run-as com.hanago.app` 写进 rootfs 的 `/root/.hanako/`。屏幕上填 `Local User` / 密码 → 登录成功，进入主界面。
5. 把本机的 `models.json`、`provider-catalog.json`、`model-catalog-v2/current.json` 拷进手机的 `/root/.hanako/`，把 `agents/hanako/config.yaml` 的 `models.chat` 改成 `{provider: deepseek, id: deepseek-flash}`，force-stop 后重开 → 界面显示「DeepSeek Flash」。
6. 经 `adb forward tcp:38999 tcp:37244` 用 PC 上的 `bundle/cli.js` 对手机服务发 `In one short sentence, what is 1+1?`：服务日志 `[deepseek reasoning] event=message_end ... model=deepseek-flash stopReason=stop`，会话文件里有 user + assistant 两条，回复「1+1 equals 2.」。手机屏幕上的对话页同步显示出问答与 MOOD 块（`_lab/phone_final.png`）。

### 还没解决 / 没做（12-19 下午更新）

- 聊天输入框：手指正常（见下方 15:25 节）；只是 `adb shell input tap` 不聚焦（自动化输入限制）。
- `node-pty` 没有 linux-arm64 预编译，未编。
- `bubblewrap`：用不了（见下）。

### 12-19 下午：前台服务、硬链接、重新安装

- **前台服务**：新增 `HanaEngineService`（通知渠道 `hana-engine`，`START_STICKY`，常驻通知「Hana 正在运行」）加 `EngineHost` 单例（共享 port / logs）。MainActivity 不再自己拉起引擎，只轮询 EngineHost 把日志刷屏、port 出现后把 GeckoView 指向 `/mobile/`。Manifest 加 `FOREGROUND_SERVICE`、`POST_NOTIFICATIONS` 与 `<service>`。Android 12（EMUI）首次安装会弹「是否允许 Hana 发送通知」权限框，要点「允许」。
  实测：按 HOME 30 秒后 `com.hanago.app` 进程、`libproot.so`、`node` 都还在，adb forward 的 `/mobile/` 仍 200。Activity 销毁不再连带杀引擎。
- **硬链接**：base tar 里 2 条硬链接（`perl5.38.2 → perl`、`uncompress → gunzip`）在 Android 12 的 toybox tar 下报 `can't link ... Permission denied`（app 进程建不了硬链接）。改 `build_rootfs_arm64.py`：第二遍读 tar 把硬链接落成普通文件。新 payload 356.0 MB（原 354.6），fresh install 后 `perl5.38.2`（3942240 B）与 `uncompress`（2346 B）都是完整文件。
- **bubblewrap 死路**：真机 kernel 5.10.43 的 `unshare(CLONE_NEWUSER)` = `-1 EINVAL`（探针 app 实测）——内核没开 user namespaces。bwrap 无特权沙盒靠它，装了也没用，未加入 rootfs。
- **APK 增量打包的坑**：改 asset 后直接 `assembleDebug` 出来的 APK 是 801 MB（旧 payload 字节留在 zip 里）；先 `gradlew clean` 再打是 448.3 MB。以后换 payload 记得 clean。
- **fresh install 重测**：adb uninstall → install（448.3 MB）→ am start → 37 秒后 `server-info.json` 出现（含解压）→ 按新 userId 重写 `local-user-auth.json`、拷 models 等、重启 → 登录页用 `Local User / hana-go` 登录成功 → 主界面显示 DeepSeek Flash。
- **基线**：已安装后二次启动（am start → server-info）≈ 17.1 s；`dumpsys meminfo com.hanago.app` PSS 125 MB / RSS 180 MB（含 GeckoView）；node 进程 RSS ≈ 170 MB。

### 15:25 拔线 + 界面内对话（用户实测）

用户拔掉 USB（无 adb）后，用手直接在手机界面打字（截图 `_lab/phone_ui_chat_intro.jpg`、`_lab/phone_ui_chat_workspace.jpg`）：

- 「你好，请简单介绍一下自己」→ Hanako 正常回复（1 次思考，带 MOOD 块）。
- 「看看工作区里面有什么吧」→ 4 次思考 · 6 项操作，列出四个位置（`/root/OH-WorkSpace/hanako`、两个 desk 文件夹、hanako 文件夹、媒体库）都是空的；并说明 shell 被平台沙盒拦住（当前环境不支持 bwrap），读、写、列目录正常。

由此确认：拔线后 App 自起引擎、登录、界面内对话、工具调用都成立；之前 `adb shell input tap` 点聊天输入框不聚焦只影响自动化输入，手指操作正常。

### 12-19 16:00–16:31：杀后台恢复与息屏 30 分钟

**杀后台恢复（15:58，`_lab/m1_resume.png`）**

- `adb shell am force-stop com.hanago.app` 后：`ps` 里 app / node 全无，uid 10338 无监听端口。
- `adb shell am start -n com.hanago.app/.MainActivity` 冷启动：18 s 端口 20143 在听（此时 `/mobile/` 503，server 还没起完）→ 21.8 s `/mobile/` 200。前台服务 `HanaEngineService` 重建，`isForeground=true`。
- 截图显示免登录直接进新对话页（登录态持久），模型还是 DeepSeek Flash。

**息屏 30 分钟（16:01:05–16:31:06，`_lab/m1_screenoff_result.txt`）**

- `input keyevent 26` 熄屏，`mWakefulness=Dozing`。
- +15 分（16:16:05）与 +30 分（16:31:06）两次检查：`mWakefulness=Dozing`；进程树原样（app 6074、node 6255/6775）；端口 20143 在听；`/mobile/` 200。
- 这台手机没把 `com.hanago.app` 加进 Doze 白名单（`dumpsys deviceidle whitelist` 无 hanago），电池 61%→63%（充电中）。16:31 点亮后停在锁屏（未解锁），引擎仍在线（`_lab/m1_wake.png`）。
- 第一次 15:59 起跑，16:00 被误点亮中断，16:01:05 重开计时。
- 检查脚本：`_lab/m1_check.ps1`（状态快照）、`_lab/m1_screenoff_wait.ps1`（15 + 15 分钟两检查点）。


### 12-19 16:40–17:00：工作台文件查看 + 上传图片（补上文件选择器）

**工作台文件查看（通过）**

- 用本机 `curl` 走 `adb forward tcp:20143` 登录后，`POST /api/workspace/upload`（1.5.118-beta 的 workbench 路由已从 `/api/mobile/workbench/*` 改名 `/api/workspace/*`，另加 `/api/studio/workspaces` 列三个本地工作区：desk（Artisan）、desk（Explorer）、hanako）上传 `workbench-probe.md` 到 hanako 工作区。
- 手机界面：右上文件夹图标 → 文件面板 →「工作室」页签 → hanako → 列表出现 `workbench-probe.md` → 点开在预览页签里渲染出 Markdown（标题、段落、列表）。截图 `_lab/phone_w9.png`（列表）、`_lab/phone_w10.png`（预览）。
- 顺带确认 1.5.118-beta 文件面板是独立的「预览页签」层：`✕` 关页签，右上 `✕` 才关面板；关掉面板后回聊天首页。

**上传图片：先发现壳缺了文件选择器，修好后通过**

- 现象：聊天输入栏的「＋」（附件，`input.attachFiles`）点下去毫无反应，不弹系统选择器也不报错。
- 根因：手机页面的附件按钮是 `<input type=file>.click()`（`CardShell` 的 `browser-file-input`，accept = png/jpeg/gif/webp + 常见音频），GeckoView 会走 `PromptDelegate.onFilePrompt`；壳里从来没设 `session.promptDelegate`，提示被静默丢弃。
- 修法（`hana-go-app/.../MainActivity.kt`）：
  1. 设 `session.promptDelegate`，`onFilePrompt` 用 `ACTION_GET_CONTENT`（`CATEGORY_OPENABLE`）起系统选择器；`prompt.type == Type.MULTIPLE`（实测=2）加 `EXTRA_ALLOW_MULTIPLE`，`mimeTypes` 传 `EXTRA_MIME_TYPES`（多类型时 type 设 `*/*`）。`onActivityResult` 里 `prompt.confirm(this, uris)` / `prompt.dismiss()`。
  2. 第二处坑：GeckoView 的 `FilePrompt.confirm` 只认 `file://`。系统文件选择器（华为 documentsui）返回的是 MediaStore document URI（`content://com.android.providers.media.documents/document/image%3A85325`），GeckoView 内部 `IntentUtils.resolveDocumentUri` 对它返回 null，页面拿到的 files 是空的，仍然没反应。改成先把 content URI 流拷进 `cacheDir/picked/<毫秒>/<DISPLAY_NAME>`，再以 `Uri.fromFile` 交回。文件名保留原名，附件胶囊才显示 `hanago_upload_probe.png` 而不是时间戳前缀。
- 验证（真机，`_lab/phone_pick9.png`、`_lab/phone_sent4.png`）：测试图 `_lab/upload_probe.png`（720×480，米色底、蓝圆、`HANA-GO UPLOAD PROBE 2026-12-19`）先 `adb push` 到 `/sdcard/Pictures/` 并 `MEDIA_SCANNER_SCAN_FILE` 播报。流程：点「＋」→ 出现 `com.android.documentsui.picker.PickActivity`（「最近」里能看到该图）→ 选中返回 → 输入框上方出现附件胶囊（缩略图 + `hanago_uplo...`）→ `adb shell input text` 写入 `what-is-in-this-image` → 点发送 → 用户气泡带图 + 文字 → 3 次思考 · 2 项操作 → DeepSeek Flash 回复描述：米色底、细线框、偏上的暗蓝实心圆、左下小字 `HANAGO UPLOAD PROBE 2026-12-19`、720×480（模型确实看见了图）。
- 附注：自动化点按的坐标要按截图实际尺寸（1020×2250）算，别按预览缩放的观感；上屏的 UI 位置以 `uiautomator dump` 的 bounds 为准。
