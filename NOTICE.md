# NOTICE

本项目（hana-go）把 HanaAgent 搬上 Android。客户端壳为自写（ADR-0008），参考 dsh-go 的 runtime 资产与思路，未 fork 其代码。

## 上游

### HanaAgent (openhanako)

- 来源：https://github.com/liliMozi/openhanako
- 许可：Apache License 2.0
- 用途：agent 引擎（server）、PWA 前端、插件与技能生态
- 义务：保留版权声明、许可文本与 NOTICE；对修改过的文件作出说明

### dsh-go（参考）

- 来源：https://github.com/ccch1mneyyy/dsh-Go
- 许可：GNU Affero General Public License v3.0
- 用途：只作为 Android 上 PRoot 运行时、rootfs 构建、保活与权限的思路参考；不含其源码

### Termux proot 等原生二进制（随 APK 分发）

- 来源：Termux 的 `proot` 5.1.107.104（x86_64）、5.1.107.105（aarch64）、`libtalloc` 2.5.0、`libandroid-shmem` 0.7
- 许可：proot GPL-2.0；talloc LGPL-3.0；android-shmem BSD-3-Clause
- 义务：保留许可与来源说明；对应源码可从 Termux 上游仓库获取；详见 `hana-go-app/tools/README.md`

### GeckoView (Mozilla)

- 来源：Mozilla GeckoView 143（`geckoview-arm64-v8a` / `geckoview-x86_64`，143.0.20250908174027），随 APK 分发
- 许可：MPL-2.0
- 用途：整页 `/mobile/` 的渲染内核（ADR-0008）；M2 表面容器改用系统 WebView（ADR-0015）
- 义务：保留声明与修改说明

## 本项目

- 名称：hana-go
- 许可：AGPL-3.0
