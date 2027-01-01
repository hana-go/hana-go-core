# 更新

2027-01-01 起议。更新分三层，各自独立：**壳 APK**（自己的版本）、**引擎 rootfs**（跟上游 Hana server 走）、**应用 / 插件**（归引擎）。

## 已定方向（2027-01-01，季）

- **更新源顺序**：Gitee → GitHub → eventuath（Gitea）。注意这和引擎首次下载的现顺序（`EngineDownloader.MIRRORS`：Gitee 分卷 → eventuath → GitHub）不一样，要不要统一待定。
- **壳 APK 走系统安装器**：下载完拉起系统安装确认框，用户点安装（「和普通应用升级一个逻辑，用户会理解」），不做静默自更新。
- **顺序**：先把引擎版本显示在关于页 → 壳 APK 更新 → 最后做引擎更新（它要先解决数据迁移与产物发布）。
- **检查时机**：关于 / 设置里手动「检查更新」+ 启动时静默看一眼（有更新就在关于页给提示）。
- **应用 / 插件更新**归引擎自己（引擎侧已有 `/api/extensions/market/*`、`/api/extensions/updates`、`/api/extensions/:ref/update`、`/api/extensions/install` 等，应用侧有 `/api/apps`；注意 1.5.118-beta 里没有 `/api/plugins/marketplace` 这个路由），壳不做更新逻辑，最多在设置页留入口。

## 1. 壳 APK 更新（com.hanago.app）

现状：壳里没有检查 / 下载 / 安装代码，靠 `adb install` 或手动传 APK。

- **版本比较**：`versionCode`（当前 4）；`versionName` 按 ADR-0014 带适配引擎版本（0.4.0-alpha-1.5.118-beta）。
- **前提：固定签名**。仓库里没有 `signingConfigs` / keystore（全仓 grep 零命中），现在走的是 AGP 默认 debug 签名——本机用本机的 debug keystore，GitHub 托管 runner 每次运行自己生成一个新的。后果：本机打的包和 CI 打的包不能互相覆盖，两次 CI 构建之间也不能覆盖。**壳更新之前必须先固定一个签名**（正式 keystore），否则下载来的 APK 覆盖安装会被系统拒绝（签名不一致）。
- **更新源**：release 资产（APK + `.sha256`）。约束：
  - online 包约 103 MB（本机构建在 103–104 MB 之间漂）。**2027-01-01 实测**：Gitee 单附件上限按 100 MiB 口径，103,322,392 B 的 online 能传；458,113,003 B 的 offline 报「文件大小已超出限制：100 MB」。Gitee 还有单仓库附件总量 1 GB 的硬限制（`v0.1.0-m1` 的 payload 四卷占 356 MB，2027-01-01 起 Gitee 只多挂一个 online 包 ≈103 MB，发版前要算额度，不够先清旧 release 附件）。
  - self-hosted Gitea（`hub.eventuath.com`）的附件上限受它自己的 `app.ini` 控制，没核过，待定。
  - GitHub release 没有这个限制；`.github/workflows/build-apk.yml` 在推 tag 或传 `release_tag` 时会把 offline / online 两个 APK 连同同名 `.sha256` 挂上去。
  - **现状（2027-01-01 起）**：GitHub release 有 offline / online 两个包（CI 自动传）；Gitee release 手工镜像 online 包 + sha256（offline 放 GitHub）；eventuath 仍没有 APK。
- **下载**：可复用 `EngineDownloader` 的流式下载 + sha256 校验思路（现在是给 rootfs 写的，可泛化）；下到 cacheDir，对 release 里的 `.sha256` 校验。
- **安装**：manifest 加 `REQUEST_INSTALL_PACKAGES`（targetSdk 28，需要用户允许「未知来源」）；用 FileProvider 给 content:// URI，`ACTION_VIEW` + `application/vnd.android.package-archive` + `FLAG_GRANT_READ_URI_PERMISSION`，系统弹安装确认。覆盖安装保数据（prefs、`files/runtime/rootfs` 都在，同签名前提下）。
- **检查**：要读各源的最新版本信息（release API 或一个静态版本清单 JSON，形式待定）。

## 2. 引擎 rootfs 更新

现状：`RuntimeInstaller.ensureInstalled()` 只看 `runtime/rootfs.ready` 和入口文件，有就跳过；`EngineDownloader.download` 只在缺 payload 时才走。没有版本比较、没有替换路径。注意现有 `unpackInto` 会直接 `rootfs.deleteRecursively()`，**不能把「重跑 ensureInstalled」当成更新路径**（会把 `/root/.hanako` 一起删掉）。

- **版本来源**：`opt/hana-server/package.json` 的 `version` 是新 rootfs 自带的、解压完就能读，作为新版的权威；`runtime/rootfs/root/.hanako/server-info.json` 的 `version` 是引擎启动（ready）之后才写的，用来确认引擎起来了并给「关于」页显示（两者应该一致）。现 1.5.118-beta。
- **数据在 rootfs 里**：`runtime/rootfs/root/.hanako`（配置、会话、记忆、token）——换新 rootfs 不能直接删。两个方向：先把 `/root/.hanako` 备份出来、换完回填；或把数据目录迁出 rootfs、挂载进去（更干净，但现有安装要做一次迁移）。待定。
- **发布链路**：engine CI 的 0.450.0 产物还没上 release（handoff「下一步」第 2 条「engine CI 产物回归」）；要先定引擎版挂哪个 tag、asset 怎么命名、版本清单与 sha256 放哪。
- **流程**：停引擎（前台服务）→ 下载分卷并校验 → 解压（量级参考：全新安装从解压到 server-info 约 37 秒，含 PRoot 冷启动，见 `00-facts.md`）→ 换 rootfs（保数据）→ 重启 → 读 `server-info.json` 的 `version` 确认。UI 可复用 onboarding 的下载确认 / 等待进度组件（`InitUi.kt` 的 `DownloadConfirmScreen` / `WaitingScreen` 现在是 private，复用要改可见性）。

## 3. 应用 / 插件更新

引擎提供的接口里已有（`/api/extensions/market/{search,status,refresh,sources}`、`/api/extensions/updates`、`/api/extensions/:ref/update`、`/api/extensions/install`、`/api/apps` 等），不归壳的更新逻辑管。

## 未决

1. 版本清单形式：release API（Gitee / GitHub / Gitea）还是静态 manifest JSON；Gitee 上只有 online 包（只挂 online，2027-01-01 约定），壳更新要看 online，offline 用户要更新时只能走 GitHub 或手动装。
2. 引擎更新的数据方案：备份回填 vs 数据迁出 rootfs。
3. 提示形态：关于页 / 设置页的更新提示长什么样。
4. offline / online 两个包怎么处理跨包更新；**固定签名（正式 keystore）**。
5. 引擎首次下载的源顺序（Gitee → eventuath → GitHub）与更新源顺序（Gitee → GitHub → eventuath）要不要统一。
6. Gitea（hub.eventuath.com）附件上限待核；Gitee 100M 口径已实测（见上），Gitee 总附件 1G 要按发版节奏盯（发版前算 payload + online 累计）。
