# hana-go

把 [HanaAgent](https://github.com/liliMozi/openhanako) 搬上 Android，带着 Hana 去旅行。

原项目是 [liliMozi](https://github.com/liliMozi) 的 HanaAgent：一个有记忆、有灵魂的私人 AI 助理。hana-go 给它补上一个 Android 客户端，让整套引擎跟着手机一起走，不需要电脑在线。

如果你有能力，欢迎去给[原项目](https://github.com/liliMozi/openhanako)点个 star；如果这个应用对你来说有帮助，也欢迎给我点个 star。

## 有什么

- **Android 原生壳**（纯 Kotlin + Compose）：会话列表、聊天、流式输出、思考与工具折叠、审批、附件上传、设置、初始化向导，界面照 HanaAgent 桌面端重做。
- **自带引擎**：PRoot + Ubuntu 24.04 + Node 24 + Hana server 全部在手机上跑，壳把它当 `127.0.0.1` 上的本地服务。
- **show_card 卡片**：系统 WebView 宿主页 + iframe，内嵌与全屏都能看。
- **壳自更新**：检查更新、看更新说明、下载并拉起系统安装器，带历史版本。

最新先行版 `0.6.0-alpha-1.5.118-beta`（适配 HanaAgent 内核 `1.5.118-beta`）。下载与安装见 [hana-go-app 的 Releases](https://github.com/hana-go/hana-go-app/releases)。

## 验证到哪了

- **M0 引擎落地**：Hana server 在 arm64 Linux 上完整启动，`/mobile/` 与 `/api/mobile/bootstrap` 正常，能完成一次真实对话。
- **M1 壳套 PWA**：华为 BRE-AL80（Android 12，arm64-v8a）装上自带 arm64 引擎的 APK，首次解压 → PRoot → server → 页面 → 登录 → 对话；前台服务、杀后台恢复、息屏 30 分钟、上传图片、workbench 查看均已实测。
- **M2 原生界面（进行中）**：原生会话、流式、审批条、附件、初始化向导、卡片表面、设置页、自更新，已在 x86_64 虚拟机（BlissOS 15.9.2）与真机 OPPO PEQM00（Android 13）上验证。

## 仓库

| 目录 | 角色 |
|---|---|
| `hana-go-core` | 本仓：文档、决策、路线、里程碑与工作规矩 |
| `hana-go-app` | Android 客户端（纯 Kotlin + Compose + GeckoView / 系统 WebView 表面），自带 PRoot 引擎 |
| `hana-go-engine` | Hana server 的 Android/arm64 引擎构建（rootfs.payload 脚本与文档） |

Gitee 只镜像了 `hana-go-app`（它同时也是在线下载源），core 与 engine 在 GitHub。

## 读什么

- 事实与数据：`docs/00-facts.md`
- 可行性与风险：`docs/01-feasibility.md`
- 路线与验收：`docs/02-roadmap.md`
- 已定决策：`docs/03-decisions.md`
- 接手说明：`docs/04-handoff.md`
- 工作规矩（硬约束，先读）：`docs/05-rules.md`
- M2 表面架构：`docs/06-surfaces.md`
- 设计（界面风格、初始化、设置、更新）：`docs/design/`
- 里程碑实测：`docs/milestones/`

## 已知缺口

- `bubblewrap` 用不了（手机内核没开 user namespaces），容器里的 `exec_command` 类工具会失败；其余工具正常。
- `node-pty` 没有 linux-arm64 预编译，未编（不影响启动）。
- 当前只打 `arm64-v8a`。
- 折叠屏适配未做；`state.set` 的卡片交互未验。

## 许可

AGPL-3.0。HanaAgent 本体是 Apache-2.0，原样打包并保留其 NOTICE；dsh-go 只作为 Android 运行时思路参考，未 fork，不含其源码；随包分发的 Termux proot 等原生二进制与 GeckoView 的来源与义务见 `NOTICE.md` 与 `hana-go-app/tools/README.md`。
