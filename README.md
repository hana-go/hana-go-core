# hana-go

把 HanaAgent 完整搬上 Android，带着 Hana 去旅行。

## 当前状态

**M0、M1 均已达成**。M0（`docs/milestones/M0-x64.md`）：Hana server 1.5.118-beta 在 PRoot（Ubuntu 24.04 + Node 24.23）里完整启动，53 个模型可见，冷启动 9.1 秒，RSS 364 MB，用自带 CLI 与 DeepSeek 完成一次真实往返。M1（`docs/milestones/M1-shell.md`）：华为 BRE-AL80（Android 12，arm64-v8a）装上自带 arm64 引擎的 debug APK，首次解压 → PRoot → server → GeckoView `/mobile/` → 登录 → 对话；前台服务、杀后台恢复、息屏 30 分钟、上传图片、workbench 查看均已实测。

**M2 进行中**：壳已是原生 Compose 界面（会话列表 / 消息流 / 流式 / 思考与工具折叠 / 输入），鉴权改为本机 loopback token（ADR-0012），首启初始化流程（欢迎 / 外观 / 身份 / 接模型 / 等待）已在 x86_64 虚拟机测试台（BlissOS 15.9.2，`docs/milestones/M1-x64-vm.md`）冷装跑通。show_card 卡片表面（系统 WebView 宿主页 + iframe，`docs/06-surfaces.md`）真机已确认外壳位置与样式正确，卡片内容区空白待定位。

## 要做什么

dsh-go 已经证明了两件事：Android 上可以跑一个完整的 Linux 用户态（PRoot + Ubuntu 24.04 + Node），App 可以把引擎当成 `127.0.0.1` 上的本地服务来保活、更新、申请权限。

我们要做的是把那只箱子里的引擎从 DSH 换成 Hana server，再把前端一层层换成 Hana 的语义。壳自己写（ADR-0008，纯 Kotlin + GeckoView；M2 的表面容器用系统 WebView，ADR-0015），dsh-go 只作为 runtime 资产与思路的参考。

## 仓库规划

| 目录 | 角色 | 状态 |
|---|---|---|
| `hana-go-core` | 本仓库：文档、决策、构建脚本、可行性验证 | 已建 |
| `hana-go-app` | Android App（纯 Kotlin + Compose + GeckoView / 系统 WebView 表面），自带 PRoot 引擎 | 已建（M1 完成；M2 原生界面与卡片表面进行中） |
| `hana-go-engine` | Hana server 的 Android/arm64 引擎构建（rootfs.payload 脚本与文档） | 已建（2026-12-19；CI 手动触发首跑绿，产物待设备回归；rootfs 产物现仍挂 app 仓 release） |

父目录（多仓工作区容器）不是仓库，只做容器。多仓库用 `hana-go.code-workspace` 一起打开。

## 读什么

- 事实与数据：`docs/00-facts.md`
- 可行性与风险：`docs/01-feasibility.md`
- 路线与验收：`docs/02-roadmap.md`
- 已定决策：`docs/03-decisions.md`
- 接手说明：`docs/04-handoff.md`
- 工作规矩（硬约束，先读）：`docs/05-rules.md`
- M2 表面架构：`docs/06-surfaces.md`
- 设计（界面风格、初始化）：`docs/design/`
- 里程碑实测：`docs/milestones/`

## 许可

App 侧按 AGPL-3.0 发布（ADR-0003）。壳是自写的纯 Kotlin（ADR-0008），dsh-go 只作 runtime 资产与思路参考；随包的 Termux proot（GPL-2.0）等原生二进制来源见 `hana-go-app/tools/README.md`。Hana 本体是 Apache-2.0，可打包再分发，需保留其 NOTICE。详见 `docs/03-decisions.md`。
