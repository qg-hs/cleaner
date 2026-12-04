<p align="center">
  <img src="Cleaner/Assets.xcassets/AppIcon.appiconset/appIcon256@2x.png" width="112" height="112" alt="cleaner icon" />
</p>

<h1 align="center">cleaner</h1>

<p align="center">
  <strong>轻量、纯粹、零遥测的 macOS 系统深度清理与状态栏监控工具</strong>
</p>

<p align="center">
  <a href="https://github.com/qg-hs/cleaner/releases/latest">
    <img src="https://img.shields.io/github/v/release/qg-hs/cleaner?style=flat-square&label=Release&color=f59e0b" alt="GitHub Release" />
  </a>
  <a href="https://github.com/qg-hs/cleaner/actions/workflows/package.yml">
    <img src="https://img.shields.io/github/actions/workflow/status/qg-hs/cleaner/package.yml?style=flat-square&label=Build" alt="Build Status" />
  </a>
  <img src="https://img.shields.io/badge/macOS-12.0%2B-000000?style=flat-square&logo=apple" alt="macOS 12.0+" />
  <img src="https://img.shields.io/badge/Arch-arm64%20%7C%20x86__64%20%7C%20Universal-2563eb?style=flat-square" alt="Architectures" />
  <img src="https://img.shields.io/badge/License-GPLv2%20%2F%20GPLv3-10b981?style=flat-square" alt="License" />
</p>

---

## 核心特性

- **100% 本地扫描与隐私纯粹性**：移除全部遥测埋点、第三方崩溃收集、广告弹窗及私有服务端请求；除主动检查 GitHub Release 版本更新外，所有扫描与清理逻辑完全在本地离线执行。
- **全栈开发工具链与主流应用深度扫描**：内置针对 Xcode、VS Code、Cursor、JetBrains、Node/pnpm/Bun、Python/uv/Conda、Rust Cargo、Go、Gradle、Playwright/Cypress、Ollama/HuggingFace、Homebrew、微信、飞书、Notion、Figma、Discord、Telegram、剪映、Arc、Brave 等工具链与桌面应用的定制缓存规则，支持活跃构建进程锁检测守卫。
- **开发者与系统工具箱 (`v1.0.2` 新增)**：
  - **项目构建清理 (`LMProjectPurge`)**：基于 `fts` 子树剪枝（`FTS_SKIP`）与父目录项目清单强校验，极速定位并清理 `node_modules`、`target`、`.next`、`DerivedData`、`.venv`、`Pods`、`build` 等 30+ 类跨语言构建依赖与产物，默认保护 7 天内活跃项目并支持自定义扫描目录。
  - **安装包清理 (`LMInstallerClean`)**：聚合下载目录、桌面、iCloud 云盘、Homebrew 缓存及微信/Telegram/浏览器下载源，支持 `O(1)` `pread` ZIP 中央目录零解压嗅探 `.dmg` / `.pkg` / `.iso` / `.xip` / 内嵌 `.app` 安装包，并基于 `MDItem` + `/Applications` 自动标记本机已安装项。
  - **系统维护 (`LMSystemOptimize`)**：集成终端 `sudo` Touch ID 指纹认证开关、外置与网络卷 `.DS_Store` 生成抑制、VPN 感知的 DNS 缓存刷新、QuickLook 缩略图缓存重建、离线 SQLite 数据库 `VACUUM` 碎片整理及损坏 `.plist` 偏好设置校验隔离。
  - **应用架构瘦身 (`LMAppSlim`)**：解析 Universal 通用二进制 `<mach-o/fat.h>` 头部，精准核算可剥离的非本机架构体积；内置 Apple 系统签名、App Store 回执、iOS Wrapper 等 6 重安全豁免，通过 APFS `clonefile` 写时复制副本剥离与深度重签校验，原应用移入废纸篓可逆还原。
- **多维磁盘空间治理**：
  - **大文件清理 (`CleanerBigOldFile`)**：快速定位占用超过 50MB 的大文件与陈旧文件，支持自定义目录扫描。
  - **重复文件清理 (`CleanerDuplicateFile`)**：基于哈希特征智能比对重复文件，安全释放冗余存储。
  - **相似照片清理 (`CleanerPhotoClean`)**：智能识别相似与连拍照片，整理本地图库。
  - **磁盘空间分析 (`CleanerSpaceAnalyse`)**：可视化树状图（TreeMap）直观展示磁盘目录占用分布。
  - **文件搬家 (`CleanerFileMove`)**：一键将微信、QQ 等大体积应用产出文件迁移至外置存储。
- **系统守护与全量卸载**：
  - **应用彻底卸载 (`CleanerUninstaller`)**：连根清除应用本体、偏好设置、LaunchAgents 与残留缓存，支持废纸篓拖入自动触发残留检测。
  - **开机启动项管理 (`CleanerLoginItemManager`)**：统一管理系统 Login Items 与后台 LaunchAgents / LaunchDaemons 服务。
  - **浏览器隐私清理 (`CleanerPrivacyClean`)**：支持 Safari、Chrome、Edge、Firefox 等多款浏览器的浏览记录、Cookie 与本地痕迹清理。
- **原生状态栏实时监控 (`CleanerMonitor`)**：
  - 支持在 macOS 状态栏实时展示品牌 Logo、内存占用、磁盘空间、CPU/GPU 占用、CPU 温度、风扇转速与实时上下行网速，全面适配浅色与暗黑模式。
  - 浮窗支持一键深度释放内存（`purge` + `vm_stat` 释放量量化反馈）、快速清理系统垃圾、监控高占网速与高占资源进程。
- **GitHub Releases 原生热更新 (`LMGitHubUpdater`)**：
  - 自动轮询 `qg-hs/cleaner` 最新 GitHub Release，发现新版本时自动点亮状态栏设置红点。
  - 支持在状态栏内一键下载对应当前 CPU 架构的安装包、校验解压、原子替换 `/Applications/cleaner.app` 并自动重启生效。

---

## 版本更新日志 (Changelog)

### `v2.0.3` (2026-12-04)

- **应用卸载模块深度扫描与彻底清理重构**：
  - **补齐现代 macOS 残留扫描目录**：新增 `HTTPStorages`、`Cookies`、`WebKit`（默认勾选）、`Group Containers`、`Application Scripts`、`Preferences/ByHost`、`SyncedPreferences`、`ApplicationRecentDocuments`、`/Library/PrivilegedHelperTools`、`PreferencePanes` 等高频残留路径，并内置系统保留目录保护白名单。
  - **重构匹配引擎与多包合并检索**：聚合相同 BundleID 合并子包（如 `App.app` + `App-dev.app`）全部名称与元数据，兼容 `-updater`/`_cache`/`.ShipIt`/多段 TeamID 前缀及 `.com.apple.containermanagerd.metadata.plist` 容器元数据；修复 `removeSubPathIfExist:` 误删同级前缀路径及 `LaunchDaemons` 仅按文件名过滤导致漏检的问题。
  - **修复删除执行链路与回写复活**：卸载前自动定位并终止主应用及 `.app` 内部全部子进程（如 Electron Helper/Updater），严格按「停进程 → `launchctl bootout` 卸载守护进程 → 删除文件 → `lstat` 校验 → `defaults delete` 清理 `cfprefsd` 缓存」顺序执行，防止运行中进程或系统缓存回写残留。
  - **动态 Pkg 收据匹配与详情实时重扫**：支持基于 `pkgutil --pkgs` 动态匹配应用安装包收据；修复 `LMFileItem` 误走 `mdls` 导致缓存大小显示 `0 B` 及 `uninstall.xml` 格式错误；进入“卸载详情”时异步实时重扫单应用以捕获最新残留。

### `v2.0.2` (2026-11-27)

- **修复浏览器垃圾清理引发 Chrome 控制台扩展报错的问题**：
  - **移除 `Service Worker` 缓存目录误删规则**：从 `garbage1_zh.xml` / `garbage1_en.xml`（`2026.11.27.1`）中移除 Chrome、Edge、Arc、Brave、Opera、Vivaldi、夸克浏览器的 `Service Worker/CacheStorage/` 与 `Service Worker/ScriptCache/` 清理路径，并将 Chrome `Cache` 规则精确收窄至 `Cache/Cache_Data/`，避免与 `Service Worker/Database`（LevelDB）索引失配导致 Manifest V3 扩展后台脚本持续加载失败。
  - **增加代码级硬防护与运行期缓存保护**：在 `QMFilterParse` 扫描枚举阶段强制屏蔽所有 `Service Worker` 相关路径；当目标应用处于运行态时，自动跳过 `Code Cache`、`GPUCache`、`DawnCache`、`GraphiteDawnCache`、`ShaderCache`、`GrShaderCache`、`CachedData` 及 `Application Support` 内部缓存目录，仅在宿主应用退出后清理。

### `v2.0.1` (2026-11-25)

- **守护进程加载链路与状态栏拉起稳定性修复**：
  - **消除手动退出误弹提权授权框**：移除 `Cleaner` 与 `CleanerMonitor` 在 `applicationWillTerminate` 中同步触发 `notiflyDaemonClientExit` 的冗余 XPC 调用（`CleanerDaemon` 已常驻留守），避免 Daemon 未连接时退出应用触发 `loadDaemonPlist` 弹窗并阻塞退出。
  - **阻止 `keepMonitorAlive` 无限重试弹窗**：`Cleaner/AppDelegate.mm` 优先定位当前宿主内的 `CleanerMonitor.app`；当系统取消/拒绝启动或等待回调超时时立即中止循环，不再每秒重试轰炸。
  - **现代 macOS `launchd` 服务加载与权限对齐**：`McUninstall` 安装 `com.cleaner.daemon.plist` 与 `com.cleaner.monitor.plist` 统一使用标准 `root:wheel` `0644` 权限（`CleanerDaemon` 设为 `0755 root:wheel`），`LMDaemonStartupHelper` 与 `LMPlistHelper` 优先采用 `launchctl enable` + `launchctl bootstrap system` / `kickstart` 加载守护进程。

### `v2.0.0` (2026-11-25)

- **全量品牌重构与工程去 Lemon 化（Full Cleaner Rebranding & Architecture Refactoring）**：
  - **工程与模块体系统一**：全面将主工作区与工程重构为 `Cleaner.xcworkspace`、`Cleaner.xcodeproj`、`CleanerCore`、`Tools/CleanerMonitor`、`Tools/CleanerDaemon`，并将 `localPod/` 下所有功能组件（`CleanerBigOldFile`、`CleanerDuplicateFile`、`CleanerFileManager`、`CleanerFileMove`、`CleanerHardware`、`CleanerLoginItemManager`、`CleanerNetSpeed`、`CleanerPhotoClean`、`CleanerPrivacyClean`、`CleanerSpaceAnalyse`、`CleanerStat`、`CleanerUninstaller`）及 `Podfile` / `scripts/package.sh` 完成全量迁移对齐。
  - **Bundle ID、XPC 与配置域独立化**：统一主应用（`com.cleaner.app`）、状态栏监控（`com.cleaner.monitor`）、守护进程 Mach 服务（`com.cleaner.daemon` / `LMCleanerXPCProtocol`）及套件偏好存储（`CleanerSuiteUserDefaults`）标识；更新 `LMAppUpdater` 进程检测与通知标识，并在守护进程卸载清理链路保留对历史遗留服务的兼容卸载清理。

### `v1.1.3` (2026-11-20)

- **“上网垃圾”深度重构与多 Profile 浏览器引擎升级**：
  - **Chromium 多用户 Profile 与深层缓存全覆盖**：`QMItemCreateHelper` 支持 `(Default|Profile .+)` 正则递归展开校验，Chrome / Edge / Arc / Brave / Vivaldi / 夸克浏览器 / QQ浏览器全面覆盖多用户 Profile 下的 `Cache`、`Code Cache`、`GPUCache`、`DawnCache`、`GraphiteDawnCache`、`Service Worker/CacheStorage`、`Service Worker/ScriptCache` 与 `ShaderCache`。
  - **现代 macOS Safari 沙盒路径与新兴浏览器补齐**：Safari 升级适配现代沙盒容器 `~/Library/Containers/com.apple.Safari/Data/Library/Caches/`；新增 **夸克浏览器 (`com.quark.desktop`)**、**Vivaldi (`com.vivaldi.Vivaldi`)**、**Zen Browser (`app.zen-browser.zen`)**、**Orion (`com.kagi.kagimacOS`)** 清理规则；修复现代 Opera (v100+) 版本号正则匹配失效问题；全面开启浏览器缓存 `fastmode="YES"` 快速扫描支持。
  - **Apple Mail 真实附件预检与 `0 B` 剪枝**：新增 `LMMailDirectoryHasAttachments` 校验真实邮件账户与 `Attachments` 目录，并将“上网垃圾”纳入解析期前置非空预检与扫描后 `0 B` 自动剔除，消除未配置邮箱时固定显示 `Mail缓存 0 B` 的问题。

### `v1.1.2` (2026-11-20)

- **“应用垃圾”本地动态识别与前置剪枝引擎（Dynamic Local App Discovery & Pre-Scan Pruning）**：
  - **多源本地应用自动探测**：扩展 `InstallAppHelper` 枚举范围，全面覆盖 `/Applications`（含二级子目录）、用户级 `~/Applications`、`Setapp` 订阅目录与第三方输入法，并通过真实符号链接解析物理隔离 `/System/Applications` 系统只读核心组件。
  - **全自动第三方应用缓存与日志挂载**：重构 `QMItemCreateHelper` 与 `QMXMLParse` 后置提交流水线，自动为本机安装的第三方桌面应用探测 `~/Library/Caches`、沙盒 `~/Library/Containers`、Electron / Chromium 安全缓存子目录（`Cache` / `Code Cache` / `GPUCache` / `CachedData` / `DawnCache` / `Service Worker/CacheStorage`）、系统临时缓存及 `~/Library/Logs`；严格屏蔽 `com.apple.*` 原生系统应用。
  - **$O(1)$ 非空预检与 `0 B` 噪音项剪枝**：基于 POSIX `opendir` / `readdir` / `lstat` 短路式非空探测，对未安装的软件（支持多 Bundle ID 与 `com.jetbrains.` 前缀通配符）及本地无缓存目录的 CLI 工具链在解析期直接剪枝，彻底消除未安装应用固定显示 `0 B` 的问题。

### `v1.1.1` (2026-11-02)

- **原生无感就地自动更新（Seamless In-Place Auto Update & Native Relauncher）**：
  - **零手动拖拽安装体验**：重构更新管线，彻底终结此前用户需挂载 DMG 手动拖入 `/Applications` 的繁琐痛点；新版本下载后自动解压校验，弹窗倒计时或点击“立即重启”即可自动无感就地更新并秒级拉起新版。
  - **原生脱耦守护程序 (`cleaner_relauncher`)**：采用独立 C / POSIX 辅助程序接管更新生命周期（`setsid` 脱离原进程树），优雅等待原应用进程死亡并释放文件锁，执行 APFS 目录原子重命名替换、递归清除 Gatekeeper 隔离标记（`com.apple.quarantine`）及权限修正，支持失败自动安全回滚。
  - **主应用与状态栏多端一体化**：主窗口菜单栏（`cleaner -> 检查更新...`）、关于面板（“检查新版本”按钮）及状态栏监视器统一打通 `LMAppUpdater` 架构，支持流式下载百分比、实时下载网速（MB/s）、更新日志展示与中英双语国际化。

### `v1.1.0` (2026-11-02)

- **现代 macOS (12.0 ~ 15.x+/26+) 与 Apple Silicon (M1~M5+) 深度内核架构适配**：
  - **APFS 真实可用空间校准与零子进程存储采集**：状态栏与磁盘分析统一接入 `NSURLVolumeAvailableCapacityForImportantUsageKey`，精准对齐系统访达容量口径；全面废除耗时约 30s 的 `system_profiler SPStorageDataType` Shell 子进程，改用原生挂载卷批量枚举与 SSV 卷组物理去重。
  - **Time Machine 本地快照智能瘦身**：系统维护模块新增“APFS 快照瘦身”项，自动枚举挂载点本地快照并安全触发 `tmutil thinlocalsnapshots`，一键释放巨额可回收存储空间。
  - **Apple Silicon 原生热敏传感器采集与无风扇机型适配**：引入 `IOHIDEventSystemClient` 直读 Apple Silicon PMU SOC Die 及能效/性能核传感器温度；集成用户态 `AppleSMC` 接口直读风扇转速（消除向 Root Daemon 频繁发起 XPC 唤醒）；自动识别 MacBook Air 等被动散热无风扇机型，自适应隐藏或显示“被动散热”状态。
  - **刘海屏自适应与等宽数字紧凑双行状态栏**：`MachineModel` 升级动态 `safeAreaInsets.top` 刘海屏检测；状态栏数字全量升级为 `monospacedDigitSystemFontOfSize` 消除字符跳变抖动；新增紧凑双行并列排版模式（`Compact 2-Row`），勾选多项时自动压缩顶栏占用空间，偏好设置提供手动切换。
  - **云盘 `SF_DATALESS` / `.icloud` 零下载守护**：核心扫描框架引入系统级 `LMPathIsCloudDataless` 守卫，重复文件、大文件、相似照片、磁盘空间分析四大引擎全面识别 iCloud Drive / OneDrive / Dropbox 等云端按需占位文件，杜绝扫描触发静默海量下载。
  - **macOS 13+ 登录项（`SMAppService` / BTM）全面兼容**：移除现代系统空返回盲区，结合 BTM 与 `Contents/Library/LoginItems` 深度扫描，支持跳转现代系统设置精准管理；4 大 Launchd Plist 补齐 `AssociatedBundleIdentifiers`，系统设置统一归属在 `cleaner` 名下。
  - **零唤醒低能耗后台架构（0-Wakeup Architecture）**：`CleanerMonitor` 状态栏监听屏幕休眠、合盖与锁屏通知，熄屏或锁屏态彻底挂起硬件轮询定时器实现 0 CPU Wakeup，点亮后即刻热刷新；常驻定时器注入 `timer.tolerance` 允许 XNU 内核合并中断；硬件与内存检测彻底移除 `system_profiler` 临时文件读写，全面改由 `sysctl` 与 `IOKit` 内存直读。
  - **现代权限引导与通知框架升级**：废除旧版遗留文案，统一适配现代 macOS 13~15+“系统设置 -> 隐私与安全性”路径与协议直达；全面桥接升级至 `UNUserNotificationCenter`，补齐 GitHub 热更新器全流程中英双语国际化支持。

### `v1.0.3` (2026-11-02)

- **功能列表卡片排版与防裁剪加固**：精简四大扩展工具项中文副标题字长以严格对齐原生卡片视觉节奏，并为 `ToolTableCellView` 增加双层右边界约束与多语言尾部省略守卫，消除固定列宽下的边缘硬切问题。

### `v1.0.2` (2026-10-30)

- **新增四大原生工具箱模块**（统一原生极简视觉规范，完整适配 Light / Dark 暗黑模式）：
  - **项目构建清理**：跨语言项目依赖与构建产物极速扫描清理，支持按体积/最近活动排序、时间段筛选、实时搜索与自定义目录配置。
  - **安装包清理**：多下载源磁盘镜像与安装包聚合清理，支持 ZIP 内嵌安装包零解压识别与“已安装”标签提示。
  - **系统维护**：提供 `sudo` Touch ID 开关、外置卷 `.DS_Store` 抑制开关，以及 DNS 刷新、QuickLook 重建、SQLite 碎片压缩、偏好设置校验一键维护。
  - **应用架构瘦身**：Universal 应用非本机 CPU 架构安全剥离与 APFS 写时复制原子重签，原包移入废纸篓可随时恢复。
- **主扫描规则库全面扩充**：新增 `uv`、`Bun`、`Gradle`、`Rust Cargo`、`Go build`、`Playwright`、`Cypress`、`Ollama/HuggingFace`、`Cursor`、`JetBrains`、`Arc`、`Notion`、`Figma`、`Discord`、`Telegram`、`剪映/CapCut`、Homebrew 下载缓存及系统 QuickLook/字体缓存等 22+ 项精细化清理规则（含中英双语配置）。
- **状态栏监控与视觉优化**：增强状态栏浮窗一键内存释放内核回收能力与释放容量提示；修复暗黑模式下偏好设置状态栏 `Logo` 卡片图标反色适配问题。

### `v1.0.1` (2026-10-30)

- 完成全工程品牌独立化重构（`cleaner`），彻底剥离遥测统计、崩溃上报与私有后端依赖。
- 新增 `LMGitHubUpdater` 基于 GitHub Releases 的跨架构自动检测与一键流式热更新能力。
- 建立 [`scripts/package.sh`](scripts/package.sh) 与 GitHub Actions 多架构（`arm64` / `x86_64` / `universal`）自动化构建签名发布流水线。

---

## 安装包下载

前往 [**GitHub Releases**](https://github.com/qg-hs/cleaner/releases/latest) 下载对应芯片架构的安装包：

| 适用机型 | DMG 磁盘映像 | ZIP 归档包 |
| :--- | :--- | :--- |
| **Apple Silicon (M1 / M2 / M3 / M4)** | [`cleaner-macos-arm64.dmg`](https://github.com/qg-hs/cleaner/releases/latest/download/cleaner-macos-arm64.dmg) | [`cleaner-macos-arm64.zip`](https://github.com/qg-hs/cleaner/releases/latest/download/cleaner-macos-arm64.zip) |
| **Intel (x86_64)** | [`cleaner-macos-x86_64.dmg`](https://github.com/qg-hs/cleaner/releases/latest/download/cleaner-macos-x86_64.dmg) | [`cleaner-macos-x86_64.zip`](https://github.com/qg-hs/cleaner/releases/latest/download/cleaner-macos-x86_64.zip) |
| **Universal (双架构通用版)** | [`cleaner-macos-universal.dmg`](https://github.com/qg-hs/cleaner/releases/latest/download/cleaner-macos-universal.dmg) | [`cleaner-macos-universal.zip`](https://github.com/qg-hs/cleaner/releases/latest/download/cleaner-macos-universal.zip) |

> **首次打开提示**：由于发行版采用本地 Ad-hoc 签名，首次打开若遇到 macOS Gatekeeper 拦截，可在终端执行以下命令移除隔离属性后直接运行：
> ```bash
> sudo xattr -cr /Applications/cleaner.app
> ```

---

## 模块架构

```text
cleaner
├── Cleaner/                          # 主应用容器、主窗口 UI 控制层与扩展工具箱 (ProjectPurge / InstallerClean / SystemOptimize / AppSlim)
├── CleanerCore/                    # 核心扫描规则解析与清理执行引擎 (Framework)
├── Tools/
│   ├── CleanerMonitor/               # macOS 状态栏常驻监控应用 & GitHub 热更新器 (LMGitHubUpdater)
│   ├── CleanerDaemon/                # Root 提权辅助守护进程 (XPC 通信)
│   └── PrivacyProtect/             # 摄像头与麦克风隐私调用监控组件
├── localPod/                       # 模块化功能组件库 (CocoaPods 本地子模块)
│   ├── CleanerBigOldFile/            # 大文件扫描与清理
│   ├── CleanerDuplicateFile/         # 重复文件扫描与清理
│   ├── CleanerPhotoClean/            # 相似照片识别与清理
│   ├── CleanerUninstaller/           # 应用卸载与废纸篓残留监听
│   ├── CleanerPrivacyClean/          # 浏览器隐私清理
│   ├── CleanerLoginItemManager/      # 开机启动项与后台服务管理
│   ├── CleanerSpaceAnalyse/          # 磁盘空间可视化分析
│   ├── CleanerFileMove/              # 大文件外置存储迁移
│   ├── CleanerHardware/              # 硬件传感器与系统信息采集
│   ├── CleanerNetSpeed/              # 网络接口实时流量统计
│   ├── QMCoreFunction/             # 基础系统能力、XPC 客户端与通用工具
│   └── QMUICommon/                 # 公共 UI 组件库
├── scripts/
│   └── package.sh                  # 多架构自动化编译、Thinning、签名与 DMG/ZIP 打包脚本
└── .github/workflows/
    └── package.yml                 # GitHub Actions 矩阵构建与 Release 自动发布流水线
```

---

## 本地构建与打包

### 环境要求

- **操作系统**：macOS 12.0+
- **开发工具**：Xcode 15+ 及 Xcode Command Line Tools
- **依赖管理**：CocoaPods (`gem install cocoapods` 或 `brew install cocoapods`)

### 1. 安装依赖

```bash
pod install
```

### 2. 使用自动化脚本一键构建打包

项目内置 [`scripts/package.sh`](scripts/package.sh)，支持一键编译 `arm64`、`x86_64` 或 `universal`（包含自动 `lipo` 架构瘦身、由内向外递归 Ad-hoc 签名、生成 `.dmg` 与 `.zip` 及 `SHA256SUMS.txt`）：

```bash
# 仅构建打包 Apple Silicon (arm64)
./scripts/package.sh arm64

# 仅构建打包 Intel (x86_64)
./scripts/package.sh x86_64

# 仅构建打包双架构通用版 (arm64 + x86_64)
./scripts/package.sh universal

# 一次构建 Universal 并自动拆分产出 arm64 / x86_64 / universal 全部 6 个安装包
./scripts/package.sh all
```

所有打包产物将输出在项目根目录的 `dist/` 文件夹下。

---

## CI/CD 与版本热更新发布流程

项目通过 [`.github/workflows/package.yml`](.github/workflows/package.yml) 配置了完整的 GitHub Actions 流水线：

1. 修改 [`Cleaner/Info.plist`](Cleaner/Info.plist) 与 [`Tools/CleanerMonitor/CleanerMonitor/CleanerMonitor-Info.plist`](Tools/CleanerMonitor/CleanerMonitor/CleanerMonitor-Info.plist) 中的 `CFBundleShortVersionString`（当前版本 `2.0.3`）。
2. 提交代码并推送带有 `v` 前缀的 Git Tag：
   ```bash
   git add -A
   git commit -m "release: v2.0.3"
   git tag v2.0.3
   git push origin master
   git push origin v2.0.3
   ```
3. GitHub Actions 将自动触发并行构建矩阵（`arm64` / `x86_64` / `universal`），并在构建完成后自动创建 `v2.0.3` GitHub Release 挂载全部 `.dmg`、`.zip` 和 `SHA256SUMS.txt`。
4. 已运行的 `cleaner` 状态栏客户端 (`LMGitHubUpdater`) 检测到新版本后将自动亮起设置红点，用户点击 **`发现新版本 v2.0.3（点击热更）`** 即可直接完成流式下载、解压替换与自动重启。

---

## 致谢与许可证

### 致谢 (Acknowledgements)

特别认可并致谢 [LINUX DO](https://linux.do/) 社区。

同时感谢以下优秀开源项目的奠基与启发：

- **[Tencent/lemon-cleaner](https://github.com/tencent/lemon-cleaner)**：感谢腾讯柠檬清理开源团队提供的 macOS 原生客户端基础架构、状态栏硬件监控模块及核心扫描清理引擎框架。
- **[tw93/Mole](https://github.com/tw93/Mole)**：感谢 [@tw93](https://github.com/tw93) 开源的 Mole 项目在开发者项目构建产物清理（Project Purge）、安装包嗅探、macOS 系统维护及 Universal 应用架构瘦身等能力设计上提供的优秀思路与功能启发。

### 许可证与强制署名声明 (License & Mandatory Attribution)

本项目遵循 **GPLv2 / GPLv3** 开源协议，并附加 **GPLv3 第 7(b) 条强制署名与来源标注条款 ([`NOTICE`](NOTICE) / [`LICENSE.txt`](LICENSE.txt))**：

1. `Tools/CleanerDaemon` 模块遵循 **GNU General Public License v2.0 (GPLv2)** 协议。
2. 主工程 `Cleaner`、`CleanerMonitor` 及其他功能模块遵循 **GNU General Public License v3.0 (GPLv3)** 协议。
3. **强制署名要求（Mandatory Attribution Requirement）**：
   任何个人、团队或组织在使用、复制、修改、二次打包、分发本仓库代码，或基于本仓库开发衍生作品时，**必须在项目主页文档底部（README）、软件“关于”界面以及发行产物说明中显著保留并带上本仓库地址与作者介绍**，严禁移除、遮挡或篡改：

```markdown
---
### 致谢与上游来源 (Attribution)
本项目基于 **[cleaner](https://github.com/qg-hs/cleaner)** 二次开发/构建。
- **原项目仓库**：[https://github.com/qg-hs/cleaner](https://github.com/qg-hs/cleaner)（轻量、纯粹、零遥测的 macOS 系统深度清理与状态栏监控工具）
- **原作者**：[@qg-hs](https://github.com/qg-hs)
```

> 违反上述强制署名条款（如抹除仓库地址或作者信息进行二次分发）将依据 GPLv3 第 8 条自动终止全部开源授权，作者保留追究著作权侵权责任的权利。
