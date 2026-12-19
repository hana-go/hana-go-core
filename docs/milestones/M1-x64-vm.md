# M1-x64-vm：x86_64 虚拟机测试台（BlissOS 15.9.2 on VirtualBox）

2026-12-19 晚。目的：给 x86_64 这条线一个常驻、可快照、不依赖插线的真 Android 用户态测试台——雷电 9 的定制内核拒绝 app 进程的 `ptrace(TRACEME)`（见 M1-shell 12-19 节），真机（BRE-AL80）的 USB 又极易掉线，所以用 VirtualBox + BlissOS 15.9.2（Android 12L，SDK 32，x86_64）替掉「每次插手机」的日常验证。arm64 真机保留做发布前回归。

## 结论（先看这段）

- **x86_64 上 PRoot 可行**：探针 app 在本 VM 的 app 进程里 `ptrace(TRACEME)` 成功（exit=0）；`unshare(CLONE_NEWUSER)` 仍是 EINVAL（和真机一样没有 user namespaces，bubblewrap 照旧用不了）。
- **x86_64 全链路跑通**：x86_64 构建的 APK（466.6 MB）装进 VM → PRoot → Hana server → 初始化流程（欢迎/外观/身份/接模型/等待）→ 会话列表 → 聊天一轮（「1 加 1 等于 2。」）。
- **首次跑通了 12-19 19:10–19:30 落地的「初始化」流程**（此前只过了编译与单测；arm64 真机尚未实跑，这里是 VM 里的原生 Android-x86 环境），并抓到一个真 bug：`PUT /api/preferences/models` 还在传 `utility_large`，1.5.118-beta 回 400（`shared model utility_large is no longer supported; set utility instead`）。已修（`HanaClient.saveUtilityModels` 只发 `utility`）。
- **一个没做完的坑**：这台 VM 的显示要先过 GRUB 编辑才能进系统（见下「GRUB 启动坑」），**还没把参数写进磁盘上的 grub.cfg**（guest 里没有 root：`ro.debuggable=0`、无 su；Alt+F1 的控制台只有启动日志、没有交互 shell）。目前靠 `_lab/vm/boot_bliss.ps1` 冷启动脚本 + 快照 `m1-x64-onboarded-20261219` 绕过。

## VM 规格

| 项 | 值 |
|---|---|
| 宿主 | i5-13400（16 逻辑核）/ 31.8 GB；D: 原空闲 ~68 GB |
| VirtualBox | 7.2.6r172322（`C:\Program Files\Oracle\VirtualBox\VBoxManage.exe`） |
| VM | `BlissOS15`，UUID `5f520257-31fc-40ce-927c-e6a4ecdab869`，basefolder `_lab\vm` |
| 配置 | 6144 MB / 4 vCPU / vram 128 / vmsvga / accelerate3d off / usbtablet / ps2 键盘 / 音频关 / nic1 NAT |
| 磁盘 | VDI 16 GB `_lab\vm\BlissOS15\BlissOS15.vdi`，SATA port0 |
| 镜像 | `Bliss-v15.9.2-x86_64-OFFICIAL-foss-20241011.iso`（sha256 `686d53f5…9739b`，2019557376 B） |
| 客户机 | Android 12L（SDK 32），`ro.build.display.id=SQ3A.220705.004`，`ro.bliss.version=15.9.2`，kernel `6.1.112-gloria-xanmod1`，`ro.debuggable=0` |
| 端口转发 | `adb,tcp,,5599,,5555`（`127.0.0.1:5599` → guest 5555） |
| 分辨率 | 1024×768（软件渲染，nomodeset 帧缓冲；PC_MODE 下 app 是窗口态，不是全屏） |
| 快照 | `m1-x64-onboarded-20261219`（UUID `164ed7df-0ff3-41a2-823a-0ba8e51a7eb4`，带运行状态） |

镜像下载走季的 PCL2（多线程，SourceForge 直链），校验 sha256 后放 `D:\temp-files\from-PCL\`。

## GRUB 启动坑（重要，冷启动必看）

- VMSVGA 下默认 GRUB 项（`quiet`）开机卡在内核日志（`Spectre V2 : WARNING…` 那几行，屏幕 640×480 文本），adbd 不启动。
- **能进系统的组合（实测）**：GRUB 菜单里选「BlissOS-15.9.2 2024-10-11 PC-Mode (Default) w/ FFMPEG」这一项，用 `e` 编辑，在 `linux …` 行末尾追加 ` nomodeset HWACCEL=0`，Ctrl+X 启动。约 90–120 s 到桌面，adb 上线。
- **试过不行的**：① 默认「BlissOS-15.9.2 2024-10-11」项只加 `nomodeset` → 卡内核日志；② 菜单 VM Options → 「Vbox/VMWare - No HW Acceleration」（参数是 `quiet nomodeset HWACCEL=0`）→ 也卡。能进的那次还带着 `PC_MODE=1 FFMPEG_CODEC=1 FFMPEG_PREFER_C2=1`，**有效因子没拆解**（可能是 `FFMPEG_CODEC=1` 或 `PC_MODE=1` 相关的 init 分支在起作用）；所以别把 nomodeset 当成已证实的根因。
- GRUB 的 `savedefault` 会记住上次选的菜单项（`grubenv` 里写 `default`）。现在默认项是「PC-Mode (Default) w/ FFMPEG」，所以冷启动时菜单一出来直接按 `e` 就是编辑它。
- 菜单出现在 VM 启动后 1–3 s，**超时只有几秒**，手工来不及：用 `_lab/vm/boot_bliss.ps1`（见下）。
- **参数没写进磁盘上的 grub.cfg**：guest 里拿不到 root（`adb root` 不支持，`ro.debuggable=0`；无 su；Alt+F1 的文本控制台只显示启动日志、不是 shell，敲 `id` 无回显）。可行的持久化路线：把 VDI 挂到 LinuxMint223 虚拟机里（ext4）改 `/grub/grub.cfg`，或从 live CD 里用 root 改——本次没做。

## 启动与日常操作

- 冷启动：`pwsh -File _lab\vm\boot_bliss.ps1 -Mode cold`（reset/开机 → 轮询截图等 GRUB 菜单 → `e` → 跳到 `linux` 行尾 → 追加 ` nomodeset HWACCEL=0` → Ctrl+X → 等 `adb devices` 出现 device）。
- 快照恢复（最快，免 GRUB）：`pwsh -File _lab\vm\boot_bliss.ps1 -Mode snapshot`（`snapshot restore` + `startvm --type headless`）。
- 现在 VM 是 **headless** 跑的；要看画面：VirtualBox 管理器里选 `BlissOS15` → 显示。
- 屏幕会休眠：`mWakefulness=Asleep` 时 `VBoxManage screenshotpng` 全黑、`adb shell input …` 有时会挂住。唤醒：`adb shell input keyevent 224`，再 `adb shell input swipe 512 620 512 150` 解锁。
- `Alt+F1`：切换到 Android-x86 的文本启动控制台（只读日志，不是 shell）；`Alt+F7` 回图形界面。
- 截图：`VBoxManage controlvm BlissOS15 screenshotpng <path>`；adb 有 device 时 `adb exec-out screencap -p`。

## ptrace 探针（x86_64）

探针 APK：`_lab\ptraceprobe\app\build\outputs\apk\debug\app-debug.apk`（arm64 + x86_64 两个 libprobe.so 都打了）。装进 VM 后 `am start -n com.hanago.probe/.MainActivity`，`adb logcat -s ptraceprobe`：

```text
ptraceprobe: uid=10257 euid=10257 | CapPrm: 0000000000000000 | CapEff: 0000000000000000 | Seccomp: 2 | Seccomp_filters: 1 | ctx=u:r:untrusted_app_27:s0:c1,c257,c512,c768
TRACEME ok, exit=0 |  | unshare(CLONE_NEWUSER)=-1 errno=22 (Invalid argument)
```

对照：雷电 9 同款探针是 `TRACEME: Permission denied`（uid≥10000 被拒），真机 BRE-AL80 是 TRACEME ok。→ **Android-x86（主线 6.1 内核）不封 ptrace，PRoot 可用**；bubblewrap 依旧没戏（无 user namespaces）。

## x86_64 构建与全链路

- 构建改动（本地临时改，验完已改回 arm64，未进提交）：`app/build.gradle.kts` 的 `abiFilters += "x86_64"`、`implementation("org.mozilla.geckoview:geckoview-x86_64:143.0.20250908174027")`；`app/src/main/assets/runtime/rootfs.payload` 换成 `_lab\x64\rootfs-x64.payload`（358,339,295 B，arm64 原件备份在 `_lab\arm64\rootfs-arm64.payload`；这个文件 gitignore，本地现在仍是 x64 那份，回 arm64 要换回）。`gradlew --offline :app:assembleDebug` → `app-debug.apk` 466,615,393 B。
- `adb -s 127.0.0.1:5599 install -r app-debug.apk` → Success。冷安装首次启动：解压 → 欢迎页（「Hana 在这台手机上运行」）→ 开始。
- 初始化流程全程走 UI（adb `input tap` + `input text`，Compose 输入框能聚焦；真机上 GeckoView 输入框不行）：
  1. 外观：点「浅色」→「继续」。
  2. 身份：称呼填了 `ji`（`input text` 只能 ASCII），助手名留默认 `Hanako`，记忆开 →「继续」。
  3. 接模型：选 DeepSeek 预设（URL `https://api.deepseek.com`）→ 填本机 Hana 用的那把 DeepSeek key →「测试连接并拉取模型」→ 成功，拉到 `deepseek-flash`、`deepseek-v4-pro` → 选 `deepseek-flash` →「保存并继续」。
- **第一次保存失败**：红字 `HTTP 400 /api/preferences/models: {"error":"shared model utility_large is no longer supported; set utility instead"}`（来自 `HanaClient.saveUtilityModels` 里的 `utility_large`）。改掉后重打重装，同一流程走到「等待」→ 自动完成 → 会话列表（「（空会话）0 条」）→ 点进去 → 输入 `In one short sentence, what is 1 plus 1?` 发送 → 流式回复「1 加 1 等于 2。」（`_lab\vm\shots\x7.png`）。
- 冷重启后：`setupComplete` 保留，app 重新拉起引擎（约 2 分钟到 `server-info.json` 写出、会话列表「已连接」，旧的会话自动有了标题 `One plus one equals two`，`_lab\vm\shots\after_reboot_app3.png`）。
- 相关截图都在 `_lab\vm\shots\`：`x0.png`（欢迎）、`x1.png`（400 红字）、`x4.png`（接模型页）、`x5.png`（会话列表）、`x7.png`（回复）、`after_reboot_app3.png`（重启后）。

## 还没做 / 下一步

1. **持久化 GRUB 启动参数**：改磁盘上的 `/grub/grub.cfg`（把「PC-Mode (Default) w/ FFMPEG」项的 `linux` 行加 ` nomodeset HWACCEL=0`，或把默认项固定给它）——需要 guest root，路线见上。
2. 量一下启动时间：VM 冷启动到 adb device（约 90–120 s）、引擎二次启动到 server-info（约 2 分钟）；未精确计时。
3. 以后 x86_64 的构建切换可以做成 gradle 属性（`-PhanaAbi=x86_64`），省得手改两行；本次没动，怕影响 CI（CI 现在 fetch arm64 payload 后直接打，`abiFilters` 必须是 arm64）。
4. M1/M2 的余下回归（S2 卡片空白、审批条等）可以在这个 VM 上做；x86_64 下 WebView 是主线 Chromium，和真机 EMUI 的 WebView 行为可能不同，结论要标注设备。
