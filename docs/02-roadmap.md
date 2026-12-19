# 路线与验收

## M0 引擎落地（go/no-go）

目标：Hana server 在 arm64 Linux 上完整启动，`/mobile/` 与 `/api/mobile/bootstrap` 正常。

步骤：
1. 取 Hana 源码（Apache-2.0），Node 24.12 arm64。
2. `npm ci`，处理原生模块：优先装 `linux-arm64-gnu` 平台包；`better-sqlite3` 与 `node-pty` 走 node-gyp 编译（需要 build-essential、python3）。
3. 核 `@earendil-works/pi-coding-agent` 包内原生件在 arm64 的可用性。
4. 绕过 `build-standalone-server-artifact.mjs` 的 win32/x64 硬编码，直接产出可运行的 `bootstrap.js + bundle/ + node_modules` 目录。
5. 启动服务，跑冒烟：`GET /mobile/` 200、`GET /api/mobile/bootstrap` 返回结构、创建一次会话、发一条消息。

验收：
- [ ] arm64 容器/真机上服务启动无未捕获异常
- [ ] `/mobile/` 返回完整 HTML（含 manifest 与 assets）
- [ ] 能完成一次消息往返（模型可走任意 provider）
- [ ] 记录实际内存占用与冷启动时间

progress：x86_64 模拟器（雷电 9）已达成全部四项，含一次真实消息往返（`deepseek/deepseek-flash`），数据见 `docs/milestones/M0-x64.md`。arm64 仍未验证。

载体：GitHub Actions `ubuntu-24.04-arm` runner（公开仓库免费），产物为 tar.gz + 校验和。本机无 Docker/WSL，CI 是最短路径。

## M1 壳套 PWA（v0.1，能日常用）

目标：APK 装上，能打开、能聊天、能看文件。

做法：
1. fork dsh-go，保留 Kotlin 运行时、PRoot 引导、前台服务、更新器。
2. 把 runtime 里的 DSH 引擎替换为 M0 产物。
3. Flutter 首页改为 WebView 指向 `http://127.0.0.1:42527/mobile/`，注入配对凭据。
4. 原生层补三件事：配对码输入、后台保活、通知桥接。

验收：
- [ ] 首次安装后自动解压环境并启动引擎，无手工步骤
- [ ] 杀后台再回前台，连接自恢复
- [ ] 息屏 30 分钟后仍在线（国产 ROM 需引导用户加白名单）
- [ ] 能收发消息、上传图片、查看 workbench 文件

## M2 原生聊天（v0.2）

目标：用 Flutter 重写会话列表、消息流、审批，卡片内嵌 WebView。

关键决策点：
- 是否保留 dsh-go 的 `dsh_client` 抽象，还是新写 `hana_client`（倾向后者，DSH 协议差异太大）
- 卡片渲染的 WebView 池化策略
- 流式输出的增量渲染与 Hana 的 SSE/WS 分片对齐

验收：
- [ ] 会话列表、消息、工具调用卡、审批全部原生渲染
- [ ] 长回复流式不掉帧（目标 60fps，滚动不重建整表）
- [ ] show_card 正确渲染并可交互

## M3 能力平权（v1.0）

- 终端、文件浏览、插件安装与配置
- Studio / workbench 的移动端形态
- Bridge 配置（微信 / QQ / Telegram / 飞书）
- 多 Agent 切换、记忆浏览

验收：
- [ ] 桌面端能做的事，手机端 80% 可完成（例外：Electron 专属面板、超宽布局）

## 里程碑节奏（不承诺日期）

M0 一周内出结论；M1 两到三周；M2 一个月量级；M3 以季度计。每个里程碑结束写一份 `docs/milestones/Mx.md`，记录实测数据与偏差。
