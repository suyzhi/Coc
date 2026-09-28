# Coc 翻译 · Windows 版

macOS 原版（Swift + AppKit/SwiftUI）的 Windows 移植版：常驻托盘、秒开窗口的**划词 / 输入 / 截图 / 剪贴板**翻译工具。

用 **C# + .NET 10 + WPF** 重写，功能与原版一一对应；操作系统能力按 Windows 的等价 API 实现（见下表）。

![翻译窗口](docs/translate-window.png)

---

## 一、功能对照

| 功能 | 默认快捷键 | Windows 实现 |
|---|---|---|
| 划词翻译 | `Alt+D` | UI Automation 读取焦点控件选区，失败时模拟 `Ctrl+C` 兜底（自动恢复剪贴板） |
| 输入翻译 | `Alt+A` | 托盘左键也可打开 |
| 截图翻译 | `Alt+S` | 原生 Win32 全屏框选（空格切换窗口模式，回车确认，Esc/右键取消） |
| 剪贴板翻译 | `Alt+V` | 读取剪贴板文本 |
| 截图 OCR（静默复制） | `Alt+Shift+S` | Windows.Media.Ocr 离线识别 |
| 划词替换 | 未设置 | 剪贴板 → `Ctrl+V` → 恢复剪贴板 |

翻译服务、提示词、历史记录、设置项全部保留：Google（免 Key）、DeepL、Microsoft 翻译、任意 OpenAI 兼容接口（内置 DeepSeek / OpenAI / Kimi / 通义 / 智谱 / 硅基流动 / OpenRouter / Gemini / Ollama / LM Studio 快速填充）、Anthropic Claude；AI 服务可一键切换「翻译 / 词典 / 解释 / 润色 / 总结 / 自定义」用途。

翻译窗口内：回车翻译、`Shift+回车` 换行、`Esc` 关闭、`Ctrl+P` 钉住、`Ctrl+R` 重试、`Ctrl+S` 收藏、`Ctrl+K` 清空、`Ctrl+1…9` 复制第 N 个结果、`Ctrl+Y` 历史记录、`Ctrl+,` 偏好设置。

---

## 二、macOS → Windows API 对照

| 原版（macOS） | 移植版（Windows） |
|---|---|
| `NSStatusItem` 菜单栏图标 | `NotifyIcon` 托盘图标 + 右键菜单（左键直接开输入翻译） |
| Carbon `RegisterEventHotKey` | Win32 `RegisterHotKey` + 隐藏消息窗口 |
| `AXUIElement` 读选中文本 | UI Automation `TextPattern` |
| `CGEvent` 模拟 ⌘C / ⌘V | `SendInput` 模拟 Ctrl+C / Ctrl+V |
| `screencapture -i` | 自建 Win32 全屏覆盖窗（GDI+ 绘制，物理像素坐标，多显示器/混合 DPI 都不需要换算） |
| Vision `VNRecognizeTextRequest` | `Windows.Media.Ocr`（系统自带、离线） |
| `TranslationSession`（Apple 系统翻译） | `Microsoft Translator`（Azure，需 Key；Windows 没有免 Key 的离线翻译，所以默认关闭） |
| `AVSpeechSynthesizer` | `System.Speech`（SAPI） |
| `NSPasteboard` | WPF `Clipboard` + 全格式快照/还原 |
| `SMAppService` 开机启动 | 注册表 `HKCU\...\Run` |
| `NLLanguageRecognizer` | 自研检测：脚本判定 + 停用词打分 |
| URLSession + SSE | `HttpClient` + 自写 SSE 解析（真流式） |
| SwiftUI | WPF/XAML（自绘圆角窗口、淡入动画、Markdown 渲染、流式光标） |

数据文件与 macOS 版**同构**（`settings.json` / `history.json` 字段名一致），macOS 上的配置可以直接拿来用；快捷键因为键码体系不同会自动回落到 Windows 默认值。

---

## 三、编译与运行

只需要 **.NET 10 SDK**（本机已装：`dotnet --list-sdks`）。

```powershell
cd windows

.\build.ps1                  # 编译 Debug
.\build.ps1 -Run             # 编译并启动
.\build.ps1 -SelfTest        # 编译并跑自检（不启动界面）
```

发布：

```powershell
.\build.ps1 -Publish                 # → dist\（约 25 MB，需要目标机器装 .NET 10 桌面运行时）
.\build.ps1 -Publish -SelfContained   # → dist\Coc.exe（约 173 MB 单文件，目标机器无需装 .NET）
```

自检覆盖：文本预处理、语言检测、单词判定、接口地址拼接、提示词渲染、AI 用途/服务商切换、快捷键显示、OCR 可用语言、朗读语音、Google 翻译连通性。

---

## 四、首次使用

1. 启动后托盘出现 Coc 图标，并弹出欢迎页。**左键点托盘 = 输入翻译，右键 = 菜单。**
2. 在任意应用里选中一段文字，按 `Alt+D` 试试划词翻译。
3. 想要 AI 翻译：**偏好设置 → 服务 → 添加 → 选 DeepSeek**，填入 API Key 并打开启用开关。
4. 截图 OCR 用的是系统 OCR 语言包。当前机器只装了 `zh-Hans-CN`（中文模型同时能识别英文）。要加别的语言：**设置 → 时间和语言 → 语言和区域 → 语言 → 添加语言 → 可选功能 → 光学字符识别**。

> **快捷键可能被占用**：Windows 上 `Alt+Shift+*`、`Alt+*` 经常被输入法或别的软件先抢走。
> 程序在启动时会自动检测：如果某个动作**仍是默认键**却被占用，会依次尝试备选组合（例如截图 OCR 的 `Alt+Shift+S` 被占用时改用 `Ctrl+Alt+O`），并把生效的组合写回设置、在 `coc.log` 里留记录。
> 你也可以在「偏好设置 → 快捷键」里点「录制」换成自己喜欢的组合（`Esc` 取消，`Backspace` 清除绑定）。

---

界面预览：

| 偏好设置 · 通用 | 偏好设置 · 服务（AI 编辑器） |
|---|---|
| ![通用](docs/settings-general.png) | ![服务](docs/service-editor.png) |

---

## 五、数据与日志

| 内容 | 路径 |
|---|---|
| 设置 | `%APPDATA%\Coc\settings.json` |
| 历史记录 | `%APPDATA%\Coc\history.json` |
| 运行日志 | `%APPDATA%\Coc\coc.log` |
| 自检报告 | `%APPDATA%\Coc\selftest.txt` |

偏好设置 → 高级里可以导出 / 导入配置，也可以一键打开数据目录。

---

## 六、与原版的差异

1. **Apple 系统翻译 → Microsoft 翻译**。macOS 26 有免 Key 的离线系统翻译，Windows 没有对应能力，所以换成 Azure Translator（需 Key，默认关闭）。开箱可用的是 Google 翻译。
2. **快捷修饰键 ⌥ → Alt**。`⌥D/⌥A/⌥S/⌥V` 映射为 `Alt+D/Alt+A/Alt+S/Alt+V`；窗口内快捷键用 `Ctrl` 替代 `⌘`。
3. **OCR 语言包**依赖系统安装的语言可选功能，未安装的语言会自动跳过（日志里有记录）。
4. 划词替换、朗读等行为与原版一致，但语音音色取决于系统已安装的 SAPI 语音。
5. 托盘左键行为、钉住窗口、失去焦点自动关闭（含"从未获得焦点就不关闭"的保护）都保留了。

---

## 七、目录结构

```
windows/
├── build.ps1                    构建 / 自检 / 发布
├── Coc.Windows.sln
└── Coc.Windows/
    ├── Coc.Windows.csproj
    ├── app.manifest             PerMonitorV2 DPI、Windows 10/11 声明
    ├── App.xaml(.cs)            Application：单实例、托盘、热键派发、六种翻译动作
    ├── SelfTest.cs              --selftest
    ├── Theme.xaml               配色 / 按钮 / 开关 / 滚动条样式
    ├── Resources/Coc.ico        由原版 AppIcon.icns 提取
    ├── Core/                    Models、Language(+检测)、Settings、HistoryStore
    ├── Services/                TextProcessor、Translators（Google/DeepL/Microsoft/OpenAI/Claude + SSE）、Presets
    ├── Platform/                Native(P/Invoke)、HotkeyManager、SelectionReader、Clipboards、
    │                            ScreenCapture(Win32 选区)、OcrService、Speaker、AutoStart
    └── UI/                      TranslateWindow、SettingsWindow、HistoryWindow、WelcomeWindow、
                                 TranslateViewModel、Markdown 渲染、图标、Toast
```

---

## 八、排障

| 现象 | 处理 |
|---|---|
| 划词翻译取不到选中文本 | 该控件不支持 UI Automation 时走 `Ctrl+C` 兜底，确保它没被禁用；管理员权限的程序（以管理员运行的目标应用）无法被普通权限进程模拟按键 |
| 截图 OCR 报「没有可用的 OCR 语言包」 | 按第四节安装对应语言的光学字符识别可选功能 |
| 某个快捷键不生效 | 托盘右键菜单会显示「⚠️ 快捷键注册失败」，到「偏好设置 → 快捷键」重新录制 |
| 托盘没有图标 | 查看 `coc.log`；无资源管理器外壳（如独立会话）时托盘不可用，但热键与其它功能照常 |
| 想换回默认设置 | 删除 `%APPDATA%\Coc\settings.json` 后重启 |
