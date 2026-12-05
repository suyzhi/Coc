# Coc 翻译

[English](README.md) | **简体中文**

个人使用的跨平台原生桌面翻译工具（仿 Bob）：macOS 端采用原生 Swift + AppKit/SwiftUI，Windows 端采用原生 .NET 8 + WPF + Win32 + WinRT，常驻菜单栏 / 系统托盘、秒开窗口。

## 功能

| 功能 | 默认快捷键（macOS / Windows） | 说明 |
|---|---|---|
| 划词翻译 | `⌥D` / `Alt+D` | 在任意应用选中文本后按下，在鼠标旁弹出翻译窗口 |
| 输入翻译 | `⌥A` / `Alt+A` | 打开窗口手动输入，回车翻译，⇧回车换行 |
| 截图翻译 | `⌥S` / `Alt+S` | 框选屏幕区域（空格切换窗口模式），OCR 后翻译 |
| 剪贴板翻译 | `⌥V` / `Alt+V` | 翻译剪贴板中的文本 |
| 截图 OCR | `⌥⇧S` / `Alt+Shift+S` | 框选区域，识别出的文字直接复制到剪贴板 |
| 划词替换 | 未设置 | 在可编辑区域选中文本，直接替换为译文 |

所有快捷键都能在「偏好设置 → 快捷键」中重新录制或清除。**左键点击菜单栏 / 托盘图标直接打开输入翻译，右键显示菜单。**

**翻译窗口**：多个服务同时请求，结果分卡片显示（AI 结果流式输出、支持 Markdown），可以复制、朗读、重试和折叠。支持钉住窗口（⌘P / Ctrl+P，失去焦点也不关闭）、收藏（⌘S / Ctrl+S）、重试（⌘R / Ctrl+R）、清空（⌘K / Ctrl+K）、复制第 N 个结果（⌘1…⌘9 / Ctrl+1…Ctrl+9），Esc 关闭。原文和目标语言都可以切换；目标语言选「自动」时，按首选/次选语言互译。

**翻译服务**（可添加多个，拖动排序，每个可单独启用）：
- Google 翻译（免 Key）
- Apple 系统翻译（macOS 26+，离线，需在系统设置里下载语言包）/ Microsoft Bing 翻译（Windows 免 Key）
- DeepL（API Key）
- 任意 OpenAI 兼容接口：内置 **Grok (xAI)** / DeepSeek / OpenAI / Kimi / 通义千问 / 智谱 GLM / 硅基流动 / OpenRouter / Gemini / Ollama / LM Studio 快速填充
- Anthropic Claude

**AI 用途一键切换**：每个 AI 服务可以选「翻译 / 词典 / 解释 / 润色 / 总结 / 自定义」。选中后会自动套用对应的提示词；翻译用途下，原文是单个单词时会自动改用词典式解释。展开「编辑提示词」可以完全自定义系统提示词、用户提示词和单词专用提示词，可用变量：`{text}` `{from}` `{to}` `{from_zh}` `{to_zh}`。

想要解释工具，只需在「服务 → 添加」里再加一个 AI 服务（同一服务商会自动复用 Key），用途选「解释」。它在翻译窗口里默认折叠，点一下才请求。

**界面**：窗口出现和关闭有淡入、滑入、淡出动画，高度随内容平滑变化。AI 结果逐字输出，末尾带光标；加载时显示流光骨架。复制按钮点击后会变成对勾，卡片展开和折叠也有动画。操作按钮只在鼠标悬停时出现。首次启动有引导页，可以完成授权并填入 Key。

**取词**：按下面的顺序尝试，前一种拿不到再用下一种：
1. 辅助功能读取选中文本（原生应用、终端原生选区；Safari/Chrome/Edge 网页和 Electron 应用通过网页文本标记读取，会自动打开它们的辅助功能树）
2. 终端里的 TUI 程序（Claude Code、vim/tmux 鼠标模式等）自己绘制选区，终端读不到；但它们选中时会把文本写进剪贴板，之后没离开这个终端（最长 60 秒）按 ⌥D 就取这段文本（每次复制只取用一次）
3. 点击目标应用菜单栏里的「拷贝」（不受仍按着的 ⌥ 和键盘布局影响）
4. 模拟 ⌘C（按当前键盘布局找 C 键，Dvorak 等布局也可用）

3、4 会临时占用剪贴板，读取后立即恢复。取不到时可以查看诊断日志 `~/Library/Logs/Coc/selection.log`（只记录应用、方法和字数，不记录文本内容）。

**其它**：历史记录与收藏（搜索、导出 Markdown/JSON）、文本预处理（拆分 camelCase/snake_case、合并 PDF 硬换行）、OCR 段落合并、开机启动、配置导入导出。

## 编译与安装

只需要 Xcode Command Line Tools：

```bash
./scripts/build.sh            # 生成 dist/Coc.app
./scripts/build.sh --install  # 安装到 /Applications 并启动
```

> 只装了命令行工具时，macOS 27 SDK 缺少 SwiftUI 宏插件，脚本会自动改用 26.x SDK 编译。

自检与单元测试：

```bash
.build/release/Coc --selftest  # 不启动界面，检查文本处理、语言检测和各服务连通性
swift test                     # 运行各模块单元测试（仅装 CLT 时需按 build.sh 指定 26.x SDK）
```

## 项目架构

项目按 Swift Package 多 Target 分层模块化，依赖单向流动（无循环依赖）：

```text
Coc (可执行入口)
 ├── CocUI       — 窗口、SwiftUI 视图、ViewModel、Toast 与通用组件
 ├── CocSystem   — 辅助功能取词、全局快捷键、剪贴板监听、截图 OCR、语音朗读、系统权限
 ├── CocServices — TranslationProvider 协议、TranslatorHub、HTTP/SSE、提示词渲染与各翻译服务
 └── CocCore     — 语言与检测、文本预处理、核心数据模型与预设、本地配置与历史存储
```

- `Sources/CocCore/`：纯领域模型、语言检测与代码映射、文本预处理、通用防抖 JSON 持久化与本地存储（无 AppKit/SwiftUI 依赖）
- `Sources/CocServices/`：`TranslationProvider` / `TranslationClient` 协议、`DefaultTranslationClient` 与 `TranslatorHub`、可注入 `URLSession` 的 HTTP/SSE 与提示词渲染；新增服务只需在 `Providers/` 实现 `TranslationProvider` 并注册
- `Sources/CocSystem/`：macOS 系统能力封装（仅依赖 `CocCore`）：`Selection/`（应用识别、辅助功能取词、菜单拷贝、剪贴板回退、协调器）、`Clipboard/`、`Hotkey/`、`Capture/`、`Speech/`、`System/`（权限与登录自启）
- `Sources/CocUI/`：液态玻璃设计系统（`DesignSystem/`）、通用控件（`Components/`）、翻译面板（`Translate/`，拆分状态/几何/快捷键路由与各子视图）、偏好设置（`Settings/`）、历史记录（`History/`）与引导页（`Welcome/`）
- `Sources/Coc/`：应用组装层（`AppDelegate`、`WindowManager`、`ActionCoordinator`、`StatusBarController`、`SelfTest`）
- `Tests/CocTests/`：覆盖 `CocCore`、`CocServices`、`CocSystem`、`CocUI` 全部四个库模块的单元测试

## 首次使用

1. 授予 **辅助功能** 权限（划词、划词替换需要）：系统设置 → 隐私与安全性 → 辅助功能 → 勾选 Coc
2. 截图功能首次使用时会申请 **屏幕录制** 权限
3. 在「翻译服务」里给 Grok (xAI)、DeepSeek 等 AI 服务填入 API Key，并勾选启用

> **签名与权限**：`build.sh` 第一次运行时会调用 `scripts/setup-signing.sh`，在独立钥匙串 `~/Library/Keychains/coc-signing.keychain-db` 中生成一个自签名证书，之后每次都用它签名。签名要求固定为「bundle id + 证书」，重新编译后辅助功能和屏幕录制权限不会失效。
>
> 如果系统设置里显示已开启、Coc 却提示未生效（通常是旧版本留下的授权记录），在「设置 → 通用」顶部点「重置授权」，再在弹出的系统设置里重新打开即可。屏幕录制开启后需要点「重启生效」。

数据保存在 `~/Library/Application Support/Coc/`（`settings.json`、`history.json`）。

## Windows 端原生适配

本项目已包含独立的 Windows 原生适配实现，位于 [`windows/`](windows/) 目录（.NET 8 + WPF + Win32 + WinRT OCR / TTS），详细说明与编译指南请参阅 [`windows/README.md`](windows/README.md)。

快速编译与自检：

```powershell
powershell -ExecutionPolicy Bypass -File .\windows\scripts\build.ps1 -Test -SelfTest
```
