# Coc 翻译（Windows 原生适配版）

基于 [suyzhi/Coc](https://github.com/suyzhi/Coc) 的 **Windows 原生桌面适配版本**，采用 **.NET 8 + WPF + Win32 + WinRT** 原生构建，常驻系统托盘、秒开浮窗、深度适配 Windows 10/11 浅深色主题与多显示器高 DPI。

## 功能与默认快捷键

| 功能 | 默认快捷键 | 说明 |
|---|---|---|
| 划词翻译 | `Alt+D` | 在任意应用选中文本后按下，在鼠标旁弹出翻译窗口 |
| 输入翻译 | `Alt+A` | 打开窗口手动输入，`Enter` 翻译，`Shift+Enter` 换行 |
| 截图翻译 | `Alt+S` | 框选屏幕区域（空格切换窗口吸附模式），Windows 离线 OCR 后翻译 |
| 剪贴板翻译 | `Alt+V` | 翻译剪贴板中的文本 |
| 截图 OCR | `Alt+Shift+S` | 框选区域，识别出的文字直接复制到剪贴板 |
| 划词替换 | 未设置 | 在可编辑区域选中文本，用第一个服务译文直接替换 |

**系统托盘**：左键点击托盘图标直接打开/收起输入翻译，右键显示完整菜单。

**窗口内快捷键**：
- `Enter` / `Shift+Enter`：翻译 / 换行
- `Esc`：停止朗读或关闭窗口
- `Ctrl+P`：钉住窗口（失去焦点也不关闭）
- `Ctrl+S`：收藏结果
- `Ctrl+R`：重新翻译
- `Ctrl+K`：清空输入
- `Ctrl+L`：聚焦输入框
- `Ctrl+[` / `Ctrl+]` / `Ctrl+Tab` / `Ctrl+Shift+Tab`：切换服务标签
- `Ctrl+\`：单栏聚焦 / 双栏分栏对比切换
- `Ctrl+1` … `Ctrl+9`：复制第 N 个服务的结果
- `Ctrl+Shift+C`：复制当前标签结果
- `Ctrl+Y`：历史记录与收藏
- `Ctrl+,`：偏好设置
- `Ctrl+W`：关闭窗口

## Windows 原生能力适配

- **多级划词取词**（按优先级依次尝试）：
  1. 本应用窗口内选区
  2. **Windows UI Automation (`TextPattern`) + 经典 Win32 Edit (`EM_GETSEL` / `WM_GETTEXT`)**：零剪贴板污染
  3. **终端 TUI 剪贴板监听 (`WM_CLIPBOARDUPDATE`)**：支持 Windows Terminal / WezTerm / Alacritty / mintty 等终端内运行 Claude Code、vim、tmux 自动复制选区（60 秒内单次消费）
  4. **模拟 `Ctrl+C` 兜底**：先安全屏蔽并释放残留修饰键，读取后立即完整恢复用户原有剪贴板内容（含文本、HTML、RTF、文件与图片）
  - 诊断日志保存在 `%LOCALAPPDATA%\Coc\Logs\selection.log`（仅记录进程名、方式和字数，不记录文本内容）
- **截图与 Windows 原生离线 OCR**：
  - 全虚拟桌面多显示器冻结框选遮罩（支持高 DPI 与空格切换窗口吸附模式）
  - 内置调用 **WinRT `Windows.Media.Ocr.OcrEngine`** 离线识别，自动清理 CJK 字符间多余空格并支持段落智能合并
- **翻译服务**：
  - 内置免 Key 服务：**Microsoft / Bing 翻译**（Edge 官方免费接口）、**Google 翻译**（自动跟随 Windows 系统代理）
  - **DeepL**（支持 Free / Pro Key 自动识别）
  - **OpenAI 兼容接口**（内置 DeepSeek / OpenAI / Kimi / 通义千问 / 智谱 GLM / 硅基流动 / OpenRouter / Gemini / Ollama / LM Studio 快速填充）与 **Anthropic Claude**（流式 SSE、推理思考过程折叠、自定义提示词与单词词典模式）
- **语音朗读与系统集成**：
  - 原生调用 **WinRT `Windows.Media.SpeechSynthesis`** 多语种语音朗读
  - 支持开机自动启动（写入当前用户 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`）
  - 配置与历史保存在 `%APPDATA%\Coc\`（`settings.json`、`history.json`），兼容直接导入 macOS 版 Coc 的服务配置文件

## 项目架构

严格镜像原版 macOS 分层模块化架构，保持单向依赖：

```text
Coc.App (WPF 可执行入口与界面层)
 ├── Coc.System   — Win32 热键、UI Automation 取词、剪贴板监听与快照、多屏截图与 WinRT OCR、WinRT 语音朗读、注册表自启与 DWM 主题
 ├── Coc.Services — ITranslationProvider / ITranslationClient、TranslatorHub、HTTP/SSE、提示词渲染与各翻译服务
 └── Coc.Core     — 语言与本地检测、文本预处理、核心模型与预设、防抖原子 JSON 存储、设置与历史管理
```

## 编译、测试与运行

环境要求：Windows 10 (19041+) / Windows 11，以及 **.NET 8 SDK**。

```powershell
# 编译 Release 并输出到 windows/dist/Coc-win-x64/Coc.exe
powershell -ExecutionPolicy Bypass -File .\windows\scripts\build.ps1

# 编译并运行全部 xUnit 单元测试与命令行自检
powershell -ExecutionPolicy Bypass -File .\windows\scripts\build.ps1 -Test -SelfTest

# 发布独立单文件绿色版（无需目标机器预装 .NET 8 桌面运行时）
powershell -ExecutionPolicy Bypass -File .\windows\scripts\build.ps1 -SelfContained
```

调试命令行参数：
- `Coc.exe --selftest`：无界面命令行自检
- `Coc.exe --show "Hello world"`：直接弹出划词翻译窗口
- `Coc.exe --settings [general|services|shortcuts|advanced]`：打开指定设置页
- `Coc.exe --welcome`：重新打开首次启动引导页
- `Coc.exe --silent`：静默常驻系统托盘启动
