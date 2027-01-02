# 更新

2027-01-01 起议。更新分三层，各自独立：**壳 APK**（自己的版本）、**引擎 rootfs**（跟上游 Hana server 走）、**应用 / 插件**（归引擎）。

## 已定方向（2027-01-01，季）

- **更新源顺序**：Gitee → GitHub → eventuath（Gitea）。注意这和引擎首次下载的现顺序（`EngineDownloader.MIRRORS`：Gitee 分卷 → eventuath → GitHub）不一样，要不要统一待定。
- **壳 APK 走系统安装器**：下载完拉起系统安装确认框，用户点安装（「和普通应用升级一个逻辑，用户会理解」），不做静默自更新。
- **顺序**：先把引擎版本显示在关于页 → 壳 APK 更新 → 最后做引擎更新（它要先解决数据迁移与产物发布）。
- **检查时机**：关于页手动「检查更新」+ 启动时静默看一眼（有更新就在关于页给提示）。
- **应用 / 插件更新**归引擎自己（引擎侧已有 `/api/extensions/market/*`、`/api/extensions/updates`、`/api/extensions/:ref/update`、`/api/extensions/install` 等，应用侧有 `/api/apps`；注意 1.5.118-beta 里没有 `/api/plugins/marketplace` 这个路由），壳不做更新逻辑，最多在设置页留入口。

## 1. 壳 APK 更新（com.hanago.app）

现状：壳里没有检查 / 下载 / 安装代码，靠 `adb install` 或手动传 APK。

- **版本比较**：`versionCode`（当前 4）；`versionName` 按 ADR-0014 带适配引擎版本（0.4.0-alpha-1.5.118-beta）。
- **前提：固定签名（2027-01-01 已落地）**。原先走 AGP 默认 debug 签名（本机一份、GitHub 托管 runner 每次运行新建一份），本机与 CI 的包不能互相覆盖，壳更新无从谈起。现在的做法：
  - keystore：PKCS12、RSA 4096、alias `hanago`、有效期 30 年，生成日期 2027-01-01；证书 SHA-256 指纹 `92:C7:CC:C2:A9:8B:69:59:DA:77:BC:5A:AD:C6:C7:07:BF:23:F5:2B:1F:B1:1C:FB:AB:88:19:5C:65:AA:90:0D`（公开信息，APK 里本来就有）。keystore 本体与口令在 `%USERPROFILE%\.hanako\secrets\`：`hanago-release.jks` + `hanago-signing.txt`（storeFile / storeType / storePassword / keyAlias / keyPassword / certSha256），**不进仓库**；丢了就再也发不出能覆盖安装的更新，要备份；换机时把这两个文件原样拷到新机的同一位置。
  - `app/build.gradle.kts`：`buildTypes.debug` 改挂 `signingConfigs.release`（两个 flavor 都走它）。凭据优先读环境变量 `HANAGO_KEYSTORE_PATH` / `HANAGO_KEYSTORE_PASSWORD` / `HANAGO_KEY_ALIAS` / `HANAGO_KEY_PASSWORD`，其次读仓库根 `keystore.properties`（本机用，已 gitignore）；两边都没有就回退 AGP 默认 debug 签名并打警告。
  - GitHub Actions：`.github/workflows/build-apk.yml` 从 Actions secrets 还原 keystore（`HANAGO_KEYSTORE_BASE64` + 上面三个密码/别名），打完包用 `apksigner verify --print-certs` 校验证书指纹，对不上直接 fail。
  - Gitee Go 流水线没有注入密钥（其变量是明文），产物仍是默认 debug 签名，只作编译验证用，不能当发布包。
  - 代价：固定签名之前发过的包（`v0.1.0-m1` … `v0.4.0-alpha-1.5.118-beta`）都是临时 debug 签名，**不能覆盖安装新包**，得先卸载（应用数据连同引擎和 `/root/.hanako` 会一起清掉）。之后所有构建（本机 / CI）签名一致，可互相覆盖。
- **更新源**：release 资产（APK + `.sha256`）。约束：
  - online 包约 103 MB（本机构建在 103–104 MB 之间漂）。**2027-01-01 实测**：Gitee 单附件上限按 100 MiB 口径，103,322,392 B 的 online 能传；458,113,003 B 的 offline 报「文件大小已超出限制：100 MB」。Gitee 还有单仓库附件总量 1 GB 的硬限制（`v0.1.0-m1` 的 payload 四卷占 356 MB，2027-01-01 起 Gitee 只多挂一个 online 包 ≈103 MB，发版前要算额度，不够先清旧 release 附件）。
  - self-hosted Gitea（`hub.eventuath.com`）的附件上限受它自己的 `app.ini` 控制，没核过，待定。
  - GitHub release 没有这个限制；`.github/workflows/build-apk.yml` 在推 tag 或传 `release_tag` 时会把 offline / online 两个 APK 连同同名 `.sha256` 挂上去。
  - **现状（2027-01-01 起）**：GitHub release 有 offline / online 两个包（CI 自动传）；Gitee release 手工镜像 online 包 + sha256（offline 放 GitHub）；eventuath 仍没有 APK。
- **下载**：可复用 `EngineDownloader` 的流式下载 + sha256 校验思路（现在是给 rootfs 写的，可泛化）；下到 cacheDir，对 release 里的 `.sha256` 校验。
- **安装**：manifest 加 `REQUEST_INSTALL_PACKAGES`（targetSdk 28，需要用户允许「未知来源」）；用 FileProvider 给 content:// URI，`ACTION_VIEW` + `application/vnd.android.package-archive` + `FLAG_GRANT_READ_URI_PERMISSION`，系统弹安装确认。覆盖安装保数据（prefs、`files/runtime/rootfs` 都在，同签名前提下）。
- **检查**：读静态 `update.json`（见下「界面与流程」）。

### 界面与流程（2027-01-01 定）

- **渠道**：两档——**稳定版（默认）**：只算非 prerelease 的正式发布；**先行版**：跟最新一个 release（含 prerelease）。设置项在「关于」页里一行「更新渠道」，切换后立刻重查；只影响往后收哪个渠道，不往回降版本。仓库里现在全是 prerelease，选稳定版时关于页显示「已是最新（暂无正式版）」，不拿先行版顶替。版本块旁边 prerelease 挂一枚「先行版」小标签（当前装着的版本按同样口径挂）。
- **正式版判定**（照 ADR-0014）：看版本串里**自己版本号那一段**——带 `alpha` / `beta` / `rc` 代号的是先行版（release 标 prerelease），不带的（如 `v1.0.0-1.5.118-beta`）是正式版（release 不标 prerelease）。注意引擎适配版本自带的 `-beta` 不算（`1.5.118-beta` 是引擎的代号，不是壳的）。GitHub Actions 建 release 时按这条自动判断，不再一律 `--prerelease`。
- **版本清单**：静态 `update.json`，由 CI 在 tag 构建后自动生成并提交到 `main`；更新说明（notes）取自 annotated tag 的 tag message，同一份文字也当 release 正文（单一来源，发版改成 `git tag -a … -m "…"`）。按渠道各一条 `channels.stable` / `channels.beta`（`beta` 键即先行版；可空），每条带 versionCode / versionName / prerelease / tag / 包文件名 / 大小 / sha256 / notes；顶层 `history` 数组是历史记录（最近 20 条，新的在前，每版 `{versionCode, versionName, prerelease, tag, notes}`，CI 发版时插入同 versionCode 覆盖）。Gitee 的 `main` 优先，GitHub 与 eventuath 镜像同构（2027-01-01 已落码：workflow 生成 `update.json` 并带 `[skip ci]` 推回 main，发版步骤改成 annotated tag；发布后要把 main 推到 Gitee，否则 Gitee 上旧清单会把客户端留在「已是最新」）。
- **检查时机**：① 关于页打开自动查一次（先用冷启动预取的结果秒出，再后台刷新）；② 关于页「检查更新」按钮随时手动查；③ 冷启动后静默查一次，结果 + 时间戳存 prefs，24h 节流，失败静默。不做后台定时轮询、通知栏推送、启动弹窗。
- **提示位置**：只在关于页——一个「新版本 x.y.z」块（版本号 + 「先行版」标签 + 更新说明 + 主按钮）。设置列表的条目、抽屉里的设置入口都不挂提示。
- **更新说明**：tag message（→ notes）随清单下发；新版块默认显示前三行，点「展开」看全；剥掉 markdown 符号按行排，不引渲染库。
- **历史版本**（2027-01-01 加）：关于页底部入口「历史版本 ›」进单独一页（页面标题换成「历史版本」、顶部返回链接变「‹ 关于」，系统返回键先回关于页）；列表来自 `update.json` 的 `history`，每条 版本名 + 先行版标签 + 剥掉 markdown 符号的说明；空时「暂无更新记录」；冷启动预取缓存也带 `history`，不联网也能看。
- **状态字与按钮**：`检查更新` → `检查中…` → `已是最新` / `已是最新（暂无正式版）`；新版块 `新版本 x.y.z` + 主按钮 `下载更新` → `正在下载 42%` + `取消` → `校验中…` → `下载完成，正在打开安装器…` → 安装器回来 `已更新到 x.y.z` / `安装未完成 · 重试`；下载失败 `下载失败：具体原因` + `重试`（自动换下一个源）。半截包不续传。进度目前是百分比文字，没画进度条。

## 2. 引擎 rootfs 更新

现状：`RuntimeInstaller.ensureInstalled()` 只看 `runtime/rootfs.ready` 和入口文件，有就跳过；`EngineDownloader.download` 只在缺 payload 时才走。没有版本比较、没有替换路径。注意现有 `unpackInto` 会直接 `rootfs.deleteRecursively()`，**不能把「重跑 ensureInstalled」当成更新路径**（会把 `/root/.hanako` 一起删掉）。

- **版本来源**：`opt/hana-server/package.json` 的 `version` 是新 rootfs 自带的、解压完就能读，作为新版的权威；`runtime/rootfs/root/.hanako/server-info.json` 的 `version` 是引擎启动（ready）之后才写的，用来确认引擎起来了并给「关于」页显示（两者应该一致）。现 1.5.118-beta。
- **数据在 rootfs 里**：`runtime/rootfs/root/.hanako`（配置、会话、记忆、token）——换新 rootfs 不能直接删。两个方向：先把 `/root/.hanako` 备份出来、换完回填；或把数据目录迁出 rootfs、挂载进去（更干净，但现有安装要做一次迁移）。待定。
- **发布链路**：engine CI 已改从官方安装包构建（`build-rootfs.yml`，输入 `hana_version`，见 `hana-go-engine/docs/pipeline.md`），2027-01-01 产出 1.6.74-beta payload 并在真机验证（见进度）；产物还在 Actions artifact，没上 `hana-go-app` 的 release，也还没定引擎版挂哪个 tag / asset 命名 / 版本清单放哪。
- **流程**：停引擎（前台服务）→ 下载分卷并校验 → 解压（量级参考：全新安装从解压到 server-info 约 37 秒，含 PRoot 冷启动，见 `00-facts.md`）→ 换 rootfs（保数据）→ 重启 → 读 `server-info.json` 的 `version` 确认。UI 可复用 onboarding 的下载确认 / 等待进度组件（`InitUi.kt` 的 `DownloadConfirmScreen` / `WaitingScreen` 现在是 private，复用要改可见性）。

## 3. 应用 / 插件更新

引擎提供的接口里已有（`/api/extensions/market/{search,status,refresh,sources}`、`/api/extensions/updates`、`/api/extensions/:ref/update`、`/api/extensions/install`、`/api/apps` 等），不归壳的更新逻辑管。

## 未决

1. offline / online 两个包怎么处理跨包更新（Gitee 上只有 online；暂定更新一律下 online 包——壳已装 rootfs，不需要 payload，待确认后定 update.json 字段）。
2. ~~引擎更新的数据方案：备份回填 vs 数据迁出 rootfs。~~ 2027-01-02 选「搬出再放回」：`/root/.hanako` 与 `/root/OH-WorkSpace` 同盘 rename 到 `files/runtime/keep/`，换完 rootfs 再 rename 回去；不拷贝、不动其它目录。
3. 引擎首次下载的源顺序（Gitee → eventuath → GitHub）与更新源顺序（Gitee → GitHub → eventuath）要不要统一。（引擎更新已按更新源顺序落码，Gitee 暂无 rootfs 附件，实际第一路是 GitHub）
4. Gitea（hub.eventuath.com）附件上限待核；Gitee 100M 口径已实测（见上），Gitee 总附件 1G 要按发版节奏盯（发版前算 payload + online 累计）。引擎 rootfs（1.6.74-beta 252 MB）放不进 Gitee 现在的额度，暂只放 GitHub + Gitea。

## 进度

progress（2027-01-02 0.7.0 → 0.7.1：真机验引擎更新时发现「停引擎崩 app」）

- 0.7.0 发布（tag `v0.7.0-alpha-1.5.118-beta`，versionCode 9）：app CI 出 offline/online 双包、`update.json` 写回 main；engine CI 发 GitHub release `v1.6.74-beta`（payload 252,533,124 B）并写回 `engine.json`；Gitea 镜像 3 卷手工上传（`hub.eventuath.com` 在 Cloudflare 后面，单次上传超 100 MB 被 413，要切 ≤100 MB 的 3 卷）；Gitee 镜像未同步（`engine.json` 404）、gitee token 已失效（401）。
- 真机（OPPO PEQM00，WiFi）手测：先把 rootfs 手动换回 1.5.118（原留底 `rootfs.1.5.118-beta`）；因为 Gitee/Gitea 的 `engine.json` 还没镜像、手机到 `raw.githubusercontent.com` 不通（浏览器卡加载），测试时往 SharedPreferences `hana_init` 注入 `engine_update_prefetch` 缓存。关于页出现「新引擎 1.6.74-beta」，更新引擎 → 确认更新 → 取消下载有效（`.part` 删掉）；再点更新，GitHub 源只有 23 KB/s（Gitea 约 1.3 MB/s），清单 mirrors 改成 Gitea 在前；下完 252,533,124 B 校验通过 → **停引擎时 app 进程崩**。
- 根因：`ProotLauncher.stop()` 的 `process.destroy()` 打断 stdout/stderr 读线程的阻塞读（`InterruptedIOException: read interrupted`），线程里未捕获 → FATAL，整个进程被杀。修：两个读线程加 try/catch 收尾异常（`ProotLauncher.kt`）。0.7.1（versionCode 10）修并重发；payload 还在 cache，重试走缓存命中不重下。
- 0.7.1 真机再试（缓存命中 → 校验 → 停引擎）：变「引擎没能停下来（20 秒超时）」——`Process.destroy()` 发 SIGTERM 对 proot 无效（同 uid 也 kill 不动：EPERM，dumpable 被关）；真正能停的是 proot 追踪的 node：`run-as` 下 `kill -s TERM <node>` 后 node 与 proot 一起退了。修：`ProotLauncher.stop()` 先读 `/proc/<proot>/task/<proot>/children`，给子进程发 `/system/bin/kill -s TERM`，再 `destroy()` 兑底；pid 用反射取（`Process.pid()` 解析不到）。0.7.2（versionCode 11）修并重发。
- 0.7.2（versionCode 11）再试：仍是「20 秒超时」——OPPO 内核没开 `/proc/<pid>/task/<tid>/children`，`childPids()` 读不到东西。0.7.3（versionCode 12）：停引擎改成逐个扫 `/proc` 下各进程 `stat` 看 `ppid` 找 proot 的子进程（node），信号改用 `android.system.Os.kill(SIGTERM)`。坑：Kotlin 块注释嵌套，注释里写 `/proc` + `/ * /` 会被当成嵌套注释开头、编译报 unclosed comment。
- **0.7.3 真机验收通过**（OPPO PEQM00，2027-01-02 15:43）：关于页「新引擎 1.6.74-beta」（这次清单从 Gitee 拉到）→ 更新引擎 → 确认更新（缓存命中，校验不重下）→ 「正在准备引擎 63%…89%」→「正在启动引擎」→ 主界面「已连接」，全程 ~30 秒；`rootfs/opt/hana-server/package.json` 与 `server-info.json` 的 `version` = 1.6.74-beta；`rootfs.old` / `keep` / `rootfs.prev` 均已不在；`.hanako` 原有的 `agents`、`models.json`、`data-epoch.json` 等原目录都在（引擎跑起来后文件数从 371 涨到 3648，新版生成的新目录也在）；关于页显示「引擎已更新到 1.6.74-beta」。验后 USB 掉线过，adb reconnect 后正常。
- Gitee 配额：传 0.7.3 online 包时回 400「文件大小已超出仓库附件配额：1 GB」→ 按 RELEASING 的规矩删了 v0.4.0、v0.5.0 的 online APK 附件（共 ~206 MB）腾位后上传成功（附件 id 4500142 / 4502776）。
- **新发现（2027-01-02 17:22，未查）**：引擎更到 1.6.74-beta 后，在壳里发消息报「新建会话失败：HTTP 409 /api/sessions/new: 没有可用的模型，请先在设置中配置 API key 和模型（no_available_model）」。`.hanako/models.json` 还在（23 KB，15:45 改过），但 `models-store.json` 是 `{}`（01-01 18:22）。疑似 1.6.74 从新的 model store 读而旧数据没迁过去（或迁移需要触发）。下一步：看 1.6.74 的引擎日志 / models 迁移逻辑。
- 过程中也验了：Gitee 新 token 可用后，三仓 main（含 tags）强推到 Gitee（Gitee 侧历史 SHA 与 GitHub 不同，需强推）、建了 Gitee release `v0.7.1`（online 包 103,551,744 B + sha256），`update.json` / `engine.json` 在 Gitee 上已可读（200）。

progress（2027-01-02 引擎 rootfs 更新落码（壳侧 + 引擎 CI），未真机、未推）

- **壳侧**：新 `EngineUpdate.kt`，关于页在应用更新栏下多一栏「引擎更新」（装了引擎才显示）。清单是 `hana-go-engine` 仓 main 的静态 `engine.json`：`version` / `tag` / `sha256` / `size` / `notes` / `mirrors`（每项是一组按序拼接的分卷 URL）；清单源 Gitee → GitHub → Gitea（与壳更新同）；冷启动 24h 节流预取 + 进关于页自动查；「更新引擎」→ 二次确认「确认更新」→ 下载（可取消、中断重试缓存命中不重下）→ sha256 校验 → 停引擎（`stopService`，20 秒内等 `EngineHost.exitedAt` 确认 proot 已退）→ `RuntimeInstaller.replaceRootfs` → 重启引擎 → 轮询 `server-info.json` 的 `version` 对上才算完成（180 秒上限，错误态快返）。
- **换 rootfs**：解包到 `base/ubuntu`（失败不动旧 rootfs）→ 旧 rootfs 的 `root/.hanako`、`root/OH-WorkSpace` rename 到 `base/keep/` → 旧 rootfs 改名 `rootfs.old`、`ubuntu` 改名 `rootfs` → 数据放回 → 旧 rootfs 改名为 `rootfs.prev` 先留着（新引擎版本对上了才 `dropPreviousRootfs` 删，失败时还留着旧的一份）→ 校新 rootfs 的 `package.json` 版本与清单一致。中途被杀由 `RuntimeInstaller.recoverAfterInterruptedReplace`（`HanaEngineService.boot` 开头调）把旧的放回 / 把数据放回；回滚失败时保留现场报错，不删 `rootfs.old` / `keep`。审查（hana-artisan）后补：`checkNow` 结果不覆盖下载/换入/重启中的状态、取消只在下载阶段且校验/改名后再校 token、`ProotLauncher.stop()` 返回是否有进程（服务在 proot 启动前被停也写 `exitedAt`）、失败后只在确认停过引擎时才重启（否则置 ERROR 交界面「重试」）。
- **引擎 CI**：`build-rootfs.yml` 增 `publish`（默认 true）与 `notes` 输入：发 GitHub release `v<hana_version>`（`rootfs-arm64.payload` + `.sha256`）并写 `engine.json` 回 main（`[skip ci]`，与旧文件一致就不提交）；`permissions` 改 `contents: write`。`mirrors` 列两路：GitHub release 整包，与 Gitea 镜像仓 `hub.eventuath.com/shijibushiji/hana-go-engine` 同 tag release 的 3 卷（`rootfs-arm64.payload.001-.003`，各 ≤100 MB，Cloudflare 单次上传上限 100 MB 会被 413；未传时 404 自动换源）。Gitee 额度放不下 rootfs，不列。
- **单测**：`EngineUpdateLogicTest`（5 例：清单解析 / 非法清单 / mirrors 校验 / 版本三段比较 / 可更新判定）通过；`:app:testOfflineDebugUnitTest` 全绿。
- **未做 / 未验**：真机（1.5.118 → 1.6.74 换入：数据完整、迁移 81→94、重启耗时）；app CI 的 offline payload 仍取 `v0.1.0-m1` 的 1.5.118（未切到引擎 release）。2027-01-02 13:2x 已发：app tag `v0.7.0-alpha-1.5.118-beta`（versionCode 9，offline/online APK）、engine release `v1.6.74-beta`（payload 252,533,124 B，sha256 `c531fa43…3619`）+ `engine.json` 写回 main；Gitea 镜像 3 卷已上传（Cloudflare 限 100 MB）。Gitee 镜像未同步、gitee token 已失效（401），本版 Gitee release 的 online 包未传。

progress（2027-01-01 0.6.1 → 0.6.2：agent 列表的误改与回退）：0.6.1（versionCode 7）把 `HanaClient.listAgents()` 的请求加了 `&includeSubagentPool=1` 恢复三个按钮，当天补审查（hana-artisan）查出方向错了：1.6.74-beta 的 subagent pool 成员（Artisan / Explorer）不能领新会话，服务端 `assertCanCreateMainSession` 抛 409 `code_pool_primary_session_forbidden`（bundle 里核过），默认列表只给 Hanako 是有意设计。0.6.2（versionCode 8）回退成 `?fresh=1`：1.6.74-beta 只剩 Hanako（对的），1.5.118-beta 仍然三个；0.6.1 保留不撤。

progress（2027-01-01 引擎 rootfs：CI 产物真机回归 + CI 改从官方安装包构建）：
- 旧路（从 liliMozi/openhanako 源码 main 快照建 0.450.0）：真机把 1.5.118-beta rootfs 换成 0.450.0 payload（`.hanako` 回填）后启动被 `HANA_DATA_EPOCH_BLOCKED` 拦住（0.450.0 内核 epoch=1，数据 epoch=3）；把 data-epoch.json 临时降到 1 绕过，13 秒 ready、界面已连接，但公开 main 停在 2026-10-11 的 0.450.0 快照，比 1.5.118-beta 旧，不能当更新目标 → 弃用源码路径，rootfs 换回 1.5.118-beta。
- 新路（`build-rootfs.yml` 改从官方 release 的 `HanaAgent-<ver>-Linux-amd64.deb` 抽 seed 的 server-app，`npm ci --os=linux --cpu=arm64` 重装依赖 + better-sqlite3 node-v137 预编译）：run 53143020475 全绿（1m42s）→ payload 252,528,313 B（sha256 fce6b2bf…3c29）。真机（OPPO PEQM00）：在 1.5.118-beta 的 `.hanako`（epoch 3）上换入 1.6.74-beta，13 秒 ready，dataVersion 81→94 迁移跑完，epoch 仍 3，server-info version=1.6.74-beta，界面已连接；原 rootfs 留底 `rootfs.1.5.118-beta`。
- 发现：1.6.74-beta 的 `/api/agents` 默认列表不再含 subagent pool 的 Artisan / Explorer（需 `includeSubagentPool: true`），0.6.0 壳的 agent 三选一只剩 Hanako。起初以为要跟（0.6.1 加了 `&includeSubagentPool=1`，真机上按钮确实恢复），但审查发现这些 pool 成员不能领新会话（见上面 0.6.1 → 0.6.2 那条）：默认列表只给 Hanako 是有意设计，壳不改才对。

progress（2027-01-01 真机验证，0.5.0 → 0.6.0，OPPO PEQM00）：0.5.0 的关于页（先行版）自动查到新版本 0.6.0 → 下载更新（正在下载 0% → …，Gitee 源）→ 校验 → 系统安装器弹出（adb 仍然点不动 ColorOS 的「安装」）→ 返回键退出 → 关于页显示「安装未完成 · 重试」→ 用应用缓存里同一个包 `pm install -r` → 启动 0.6.0：关于页显示「已更新到 0.6.0-alpha-1.5.118-beta」（静默刷新没把它顶掉）、应用版本 `0.6.0-alpha-1.5.118-beta · 先行版`；历史版本 5 条（0.6.0 置顶，说明来自新 tag 的 tag message）。CI 的 update.json / history 维护在真实发版里跑通（beta→6、history 6,5,4,3,2）。设置「我与助手」两页 / 自动保存底部提示 / 下拉浮层同一版本真机验过；`PUT /api/config {"user":{"name":…}}` 验证是合并不是整体替换。

progress（2027-01-01 真机验证，OPPO PEQM00 / Android 13，重装 0.4.0 online 包 → 初始化 v2 从零走通）：关于页应用版本挂「· 先行版」、引擎版本 1.5.118-beta、渠道切换正常（稳定版默认显示「已是最新（暂无正式版）」，切先行版→「已是最新」，切换瞬间「检查中…」）。发 `v0.5.0-alpha-1.5.118-beta`（annotated tag）后 CI 写出 `update.json`；手机切先行版→新版块（新版本 + 先行版标签 + 说明三条可展开 + 下载更新）；点下载更新 → 正在下载 x%（Gitee 源，103MB 约 40s）→ 未授「安装未知应用」→ 「需要允许安装未知应用」+ 跳系统设置（toggle 打开后回关于页点「重试」→ 系统安装器弹出，显示版本 0.5.0-alpha… / 98.6 MB）。ColorOS 安装器的「安装」按钮 `adb input tap` 点不动（系统界面不吃注入），用 `pm install -r` 代劳 → 覆盖安装成功、数据保留（引擎端口 26791 不变）、关于页显示 0.5.0-alpha… · 先行版 + 「已是最新」。**已更新到 x.y.z 未在真机看到**：升级后 `init` 设了 Installed，但进关于页的静默刷新把它顶成「已是最新」；已改成 quiet 刷新保留 Installed（待下版验证）。

progress（2027-01-01）：壳 APK 自更新客户端与 CI 落码（未真机、未实跑 CI）。新增 `UpdateCenter.kt`（`UpdateChannel` / `UpdateInfo` / `UpdateState` 十个状态 / `AppUpdate` 单例：init、冷启动 24h 节流预取、`checkNow(quiet)`、切渠道重查、流式下载 + sha256 校验 + 可取消、FileProvider 拉起系统安装器、ON_RESUME 结算已安装/未安装）；关于页加「更新渠道」两选与状态区；`AndroidManifest` 加 `REQUEST_INSTALL_PACKAGES` 与 FileProvider；`InitPrefs` 加渠道/上次检查/预取缓存/待安装记录；单测 `UpdateLogicTest`。CI：`build-apk.yml` 发 release 时正文取 annotated tag message、生成 `update.json` 并 `[skip ci]` 推回 main（正式版同时写 stable/beta，幂等）。**未做**：进度条（只写百分比文字）、真机验证、首次真实发版验证 CI 链路。

progress（2027-01-01）：关于页（壳）新增「引擎版本」一行——引擎在跑时取 `server-info.json` 的 `version`（正在跑的），没在跑退回已装 rootfs 的 `opt/hana-server/package.json` 的 `version`（已装版本的权威），都没有显示「未知」；`port` 变化时重读（`EngineFiles.readRunningVersion` / `readInstalledVersion`，原 `readToken` 拆出共用的 `serverInfo`）。单测与编译通过；当时无设备连接，真机未验。
