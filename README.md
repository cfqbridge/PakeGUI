# PakeGUI

基于 [tw93/Pake](https://github.com/tw93/Pake) CLI 的非官方原生 macOS 图形化打包工作台，使用 SwiftUI 与 Swift Package Manager (SPM) 构建，轻量、开箱即用。

> [!IMPORTANT]
> **优先推荐体验官方版本 — [Pake App (https://pake.run/)](https://pake.run/)**
>
> Pake 官方已推出正式图形化客户端 **[Pake App](https://pake.run/)**，拥有更丰富的高级特性（如免装 Node.js / Rust 环境、内置应用商店与广告拦截、应用更新等），价格也非常亲民。相比本仓库由个人维护的非官方公测版，官方版本在功能完整度与长期稳定性上更有保障，**强烈推荐大家优先尝试 [https://pake.run/](https://pake.run/)**。

---

## 核心特性

### 1. 统一应用工作台（Master-Detail 分栏架构）
- **任务队列模型**：以任务队列统一管理单个应用与批量应用构建任务。
- **左侧任务清单**：展示应用名称、目标 URL、输出格式徽章及实时状态（就绪 / 排队 / 编译中 / 成功 / 失败），支持右键快速打包、复制配置、删除与访达定位。
- **右侧精细配置面板**：
  - **应用核心信息**：输入 URL 自动推导应用名称；支持自定义应用版本号（默认自动对齐当前环境 Pake CLI 版本，支持一键重置）；支持本地图标选择与预览（路径失效时自动校验提示并回退至网站 Favicon 自动抓取）。
  - **窗口与外观参数**：自定义窗口宽高（默认 `1200×780`）、隐藏标题栏沉浸模式、暗黑模式开关、详细调试日志开关。
  - **高级特性与网页注入**：
    - **窗口与交互行为**：支持关闭窗口时直接退出应用实例（`--hide-on-close false`）、每次启动恢复初始打包网址（`--no-restore-last-url`）、启用 `Cmd+F` 页内搜索查找栏（`--enable-find`）、窗口始终置顶（`--always-on-top`）、允许应用内开启多窗口（`--multi-window`）、允许应用多实例多开（`--multi-instance`）、强制所有链接在应用内打开（`--force-internal-navigation`）、标题栏显示原生前进/后退导航按钮（`--navigation-buttons`）以及初始页面缩放比例（`--zoom` 50%~200%）。
    - **第三方登录弹窗支持**（`--new-window`）：适配 Google / GitHub SSO 等新窗口授权场景。
    - **系统托盘常驻与全局唤醒**（`--show-system-tray` / `--start-to-tray` / `--system-tray-icon` / `--activation-shortcut`）：开启菜单栏图标、支持启动时最小化到托盘、自定义托盘图标，以及注册系统级全局唤醒快捷键。
    - **系统权限与独立下载目录**（`--camera` / `--microphone` / `--download-dir`）：按需为应用声明 macOS 摄像头与麦克风权限，支持为单个应用指定独立的文件下载目录。
    - **User-Agent 预设与风控提示**：内置系统原生、Chrome 桌面版、Safari 桌面版预设及自定义输入，附带人机验证风险提示。
    - **CSS / JS 样式与脚本注入**（`--inject`）：支持选取本地 `.css` / `.js` 文件（针对 Pake V3.20+ 严格校验自动前置检测）或直接编写内联 CSS（提供常用排版/暗黑滤镜模板）。
  - **输出与部署（多选产物 + 按需落点）**：独立勾选需要生成的产物（`.app` / `.dmg` / `.zip`，一次编译同时产出）；勾选 `.app` 时配置应用部署目录（默认 `/Applications/Pake`），勾选 `.dmg` 或 `.zip` 时配置分发包输出目录（默认 `~/Downloads`），互不干扰且不残留多余副本。

### 2. 自动持久化、套件备份导出与一键重构
- **本地队列自动持久化**：任务列表与配置变更自动保存至 `~/Library/Application Support/PakeGUI/tasks.json`，重启应用自动恢复。
- **JSON 配置备份**：支持将队列中全部应用配置导出为 `pake-apps-suite.json`。
- **多方式导入**：支持导入 `.json` 备份文件，或直接粘贴多行 URL 文本批量生成打包任务。
- **一键重构全部应用**：Pake CLI 或本地环境升级后，可一键串行排队重建所有已配置应用，避免并发争抢 Cargo 锁与系统资源。

### 3. Pake CLI 环境维护与升级中心
- **工具链健康检测**：自动探测用户登录 Shell 的 `PATH` 与代理变量（兼容 Homebrew、`nvm` / `fnm` / `volta` / `pnpm` / `asdf` / `mise`），并行检测本地 `pake`、Node.js、Rust / Cargo 与 Homebrew 状态及版本；针对 Pake 3.21+ 校验 Node.js 最低版本（`>= 22.12`），版本偏低时触发黄灯提醒。
- **双渠道版本比对**：并发查询 npm 源与 Homebrew 官方仓库（`formulae.brew.sh`）最新发行版，按当前安装源准确区分「本渠道可升级」与「上游渠道同步中」。
- **应用内流式升级**：支持通过 `brew` / `npm` / `pnpm` 一键升级或重装 Pake CLI，并在内置控制台实时输出安装日志。

### 4. 应用部署与绿色归档
- **无残留直装部署（`.app`）**：勾选 `.app` 时在临时暂存目录完成编译并直接部署至 `/Applications/Pake`、`~/Applications/Pake` 或自定义目录，自动通过 Bundle ID 校验平滑替换同源旧版并刷新 LaunchServices 索引（即刻出现在启动台与 Spotlight 中），结果卡片支持「立即启动」与「定位」。
- **发布用分发归档（`.dmg` / `.zip`）**：支持生成标准/定制 `.dmg` 安装镜像，以及调用系统原生 `ditto` 生成保留完整代码签名的 `.zip` 绿色压缩包，统一输出至指定分发目录。

### 5. DMG 视觉与背景个性化定制
- **四种风格预设**：支持 Pake 原生默认、现代浅色极简（Modern Light）、极客深色沉浸（Dark Minimal）与自定义背景图片。
- **实时迷你预览**：在配置界面中实时预览 DMG 窗口布局、背景样式与图标拖拽指引效果。
- **Retina 原生封装引擎**：使用 `CoreGraphics` 渲染 1360×840 Retina 背景图，结合 `hdiutil` 与 Finder AppleScript（128px 图标排版）生成压缩 `UDZO` 镜像，并支持自定义挂载卷标名称。

### 6. 实时终端控制台与本地日志持久化
- 可折叠控制台实时捕获 Pake CLI（`--json`）的 `stderr` 编译输出与 `stdout` 结构化 JSON 结果，提供毫秒级时间戳、进程 PID 追踪与环境诊断信息。
- **本地日志自动落盘**：所有构建与 CLI 维护日志按日自动持久化至 `~/Library/Logs/PakeGUI/`（保留最近 30 天），控制台支持一键打开日志目录与导出 `.log` 文件。

---

## 版本号规范

PakeGUI 采用四段式语义化版本号：**`<功能性版本>.<目标兼容 Pake 主次版本>.<兼容性修订版本>`**

- 例如当前版本 **`1.3.23.1`**：
  - `1`：PakeGUI 功能性大版本
  - `3.23`：完整适配与验证的目标 Pake CLI 版本（`3.23.x`）
  - `1`：PakeGUI 兼容性与细节修订编号

---

## 环境要求

- **操作系统**：macOS 14.0 (Sonoma) 及以上，Apple Silicon (`arm64`)
- **构建工具**：Swift 6.0+ / Xcode Command Line Tools
- **运行时依赖**（供 PakeGUI 调用以打包目标网页应用）：
  - [Pake CLI](https://github.com/tw93/Pake)（`pake`）
  - Node.js（Pake `3.21+` 要求 `>= 22.12`）
  - Rust & Cargo

---

## 下载与运行

### 方式一：直接下载预编译包（推荐）

前往本仓库的 [Releases](../../releases) 页面，下载最新版本的 `PakeGUI-v*-macos-arm64.zip`，解压后将 `PakeGUI.app` 拖入 `/Applications` 即可使用。

> **首次打开提示**：由于预编译包使用 Ad-Hoc 自签名，若 macOS 提示“无法验证开发者”或“已损坏”，可在终端执行以下命令移除隔离属性后重新打开：
> ```bash
> xattr -cr /Applications/PakeGUI.app
> ```

### 方式二：从源码构建

在项目根目录执行构建脚本生成独立 `.app` 应用包：

```bash
./scripts/build-app.sh release
```

构建产物输出至 `dist/PakeGUI.app`（包含 Ad-Hoc 自签名与图标资源），直接运行：

```bash
open dist/PakeGUI.app
```

> **提示**：若启用 DMG 视觉背景定制功能，首次封装 DMG 时系统会请求授予 Finder 自动化权限（`NSAppleEventsUsageDescription`），允许后即可正常完成窗口图标排版。

---

## 项目结构

```text
.
├── Package.swift                  # Swift Package Manager 工程配置
├── Resources/
│   └── AppIcon.icns               # 应用图标资源
├── Sources/PakeGUI/
│   ├── PakeGUIApp.swift           # 应用入口与生命周期管理
│   ├── Models/                    # 配置模型、任务模型与 JSON 结果解析
│   ├── Services/                  # CLI 执行器、环境检测、升级管理、DMG 定制与后处理
│   ├── ViewModels/                # 主界面状态管理
│   └── Views/                     # SwiftUI Master-Detail 界面与各功能组件
└── scripts/
    └── build-app.sh               # Release 编译、Bundle 组装与签名脚本
```
