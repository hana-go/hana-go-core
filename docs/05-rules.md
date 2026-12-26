# 工作规矩

2026-12-19 立。工作规矩：第二、三条是硬约束（第一条已于同日由 ADR-0010 解除，留作历史）。和别的文档冲突时以本页为准。

## 一、能独立运行之前不托管（已解除，留作历史）

在能拿出一个**离开电脑独立运行的应用**之前，不建 GitHub 组织、不建远端仓库、不推任何代码、不写 CI。

「离开电脑独立运行」的判据：

- 装到手机上（先模拟器验证，后真机），断掉 PC、断掉 adb，App 自己能把 PRoot 与 Hana server 拉起来，能登录、能收发消息。

原来 ADR-0007 写的复议条件（模拟器里跑出一次聊天往返）已经在 M1-shell 达成，不再算数；本条把它收紧并延长到「独立运行」。

本地 git 照常使用，历史留在本地只是记录，不往外送。

> 2026-12-19 下午：判据已达成（真机拔线后界面可对话、带工具调用），本条已按 ADR-0010 解除——已建 GitHub 组织 `hana-go`、公开仓库与 CI。本条从限制转为历史记录；第二、三条继续有效。

## 二、commit 纪律

1. 不随手 commit。一笔 commit 只装一件事，消息写清改了什么、为什么。
2. **每次 commit 前必须开一个子代理审查本次改动，子代理要带动手权限（能执行命令，如 Hana `subagent` 工具的 `access=write`），但只审查、不改文件。** 只读子代理跑不了 `git diff`、`git status` 这类命令，拿不到完整改动，审查会流于形式。交出去的是完整的 diff（可以是 `git diff` 的原文），审的是代码健康性：
   - 正确性与边界条件、异常路径、资源释放
   - 是否引入新依赖或构建问题
   - 是否与改动意图相符、有无夹带的顺手改动
   - 二进制文件（assets / jniLibs）大小与来源是否合理
   审查没过的改动不进 commit。
3. **推到托管仓库时，先把多次 commit 合并。** 用 squash / `rebase -i` 整理成干净的提交再推，草稿历史不上去。（2026-12-19 起已上云，见 ADR-0010。）

## 三、commit 前的隐私检查

每次 commit 前跑一遍**全量**隐私检查，范围是本次提交涉及的全部文件，含二进制与生成物、commit message 本身。

要查的东西：

- 凭据：API key / token / 密码 / cookie /私钥。常见来源：`.hanako/secrets/`、`github_token.txt`、`.git-credentials`、`config.toml`、`models.json`、环境变量导出
- 个人信息：本机用户名、`C:\Users\...` 这类本机绝对路径、QQ 号、真实姓名、学校、手机号
- 内网信息：局域网 IP（`192.168.x.x`）、服务器名、端口与账号
- 日志与对话：抓包、运行日志、缓存的聊天内容、会话 JSONL
- **rootfs / 打包产物**：`rootfs.payload` 这类大文件必须来自干净的实验 rootfs。打包前确认里面没有 `~/.hanako` 下的配置、密钥、会话历史、SSH key、shell 历史。它是二进制，grep 不可靠，要按打包流程逐项确认。

检查不通过就修掉再 commit，不绕过。

## 当前挂账

无。

## 记录

2026-12-19：`hana-go-app` 的 12-06 改动（`ProotLauncher.kt`、`RuntimeInstaller.kt`、`MainActivity.kt`、`app/build.gradle.kts`、`jniLibs/x86_64/` 5 个 so、`tools/`）过子代理审查（第一轮不通过，修掉截断 payload、Gecko 资源释放等后复审）与全量隐私检查；`assets/runtime/rootfs.payload` 不入库、已 gitignore。当日隐私清理从 rootfs 里清掉的：`tmp/cli-chat*.log`、`tmp/hana.log`、`root/probe*.sh`、`root/start-hana.sh`、`root/.hanako/web-sessions.json`（空）、`root/OH-WorkSpace/`、`tmp/node-compile-cache/`；`opt/hana-server/.verified` 里的本机绝对路径与 `win32-x64` 改写为 `/opt/hana-server` 与 `linux-x64`。重打包用流式 tar 拷贝（`_lab/clean_payload.py`），保留原权限与属主（2000/shell）。下次提交若再涉及 `rootfs.payload`，过同样的流程。
