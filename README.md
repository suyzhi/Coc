# Coc

**English** | [简体中文](README.zh-CN.md)

A lightweight, native cross-platform desktop AI translator inspired by Bob — built with **Swift + AppKit/SwiftUI** on macOS and **.NET 8 + WPF + Win32 + WinRT** on Windows. Lives quietly in your menu bar / system tray and opens instantly anywhere.

## Highlights

- **Built-in AI Providers with Streaming SSE**: First-class presets for **Grok (xAI API)**, DeepSeek, Claude, OpenAI, Gemini, Kimi, Qwen, GLM, SiliconFlow, OpenRouter, Ollama, LM Studio, or any OpenAI-compatible endpoint — plus free built-in Google, Apple Translation (macOS offline), Microsoft/Bing (Windows), and DeepL.
- **One-Click AI Purpose Modes**: Switch any AI provider between **Translate**, **Dictionary**, **Explain**, **Polish**, **Summarize**, or **Custom**. Single-word selections automatically trigger dictionary mode; reasoning traces collapse cleanly.
- **Parallel Multi-Provider Comparison**: Query multiple models/engines simultaneously in tabbed or split-compare views with streaming Markdown output, pin-on-top, favorites, history export, and TTS playback.
- **Reliable Multi-Fallback Text Selection**: Captures text seamlessly from native apps, browsers/Electron (via accessibility trees), and terminal TUI tools (like Claude Code, vim, and tmux) without clobbering your clipboard.
- **Native Screenshot OCR**: Multi-monitor region/window capture using Apple Vision on macOS and offline WinRT `OcrEngine` on Windows, with smart CJK spacing cleanup and paragraph merging.

## Features & Default Shortcuts

| Action | macOS | Windows | Description |
|---|---|---|---|
| Selection Translate | `⌥D` | `Alt+D` | Translate selected text in any app near the cursor |
| Input Translate | `⌥A` | `Alt+A` | Open input popover (`Enter` to translate, `Shift+Enter` newline) |
| Screenshot Translate | `⌥S` | `Alt+S` | Capture screen region (`Space` toggles window snap), OCR & translate |
| Clipboard Translate | `⌥V` | `Alt+V` | Translate current clipboard text |
| Screenshot OCR | `⌥⇧S` | `Alt+Shift+S` | Capture region and copy recognized text directly to clipboard |
| Selection Replace | Unassigned | Unassigned | Replace selected text in editable fields with translation |

All global shortcuts can be recorded or cleared in **Settings → Shortcuts**. Left-click the menu bar / tray icon to open Input Translate; right-click for the full menu.

**Window shortcuts**: Pin (`⌘P` / `Ctrl+P`), Favorite (`⌘S` / `Ctrl+S`), Retry (`⌘R` / `Ctrl+R`), Clear (`⌘K` / `Ctrl+K`), Copy Nth result (`⌘1`–`⌘9` / `Ctrl+1`–`Ctrl+9`), Split compare (`Ctrl+\` on Windows), Dismiss (`Esc`).

## Supported Providers

Add multiple providers, drag to reorder, and toggle each independently:

- **Grok (xAI)** — Built-in preset targeting `https://api.x.ai/v1` (`grok-4.20-0309-non-reasoning`, `grok-4.20-reasoning`, `grok-4.7`) with SSE streaming and collapsible reasoning output.
- **OpenAI-Compatible LLMs** — Built-in presets for DeepSeek, OpenAI, Kimi, Qwen, GLM, SiliconFlow, OpenRouter, Gemini, Ollama (local), LM Studio (local), and custom endpoints.
- **Anthropic Claude** — Native Claude Messages API streaming.
- **Traditional Engines** — Google Translate (no key), Apple System Translation (macOS 26+ offline), Microsoft/Bing Translate (Windows, no key), DeepL (Free/Pro API key).

### Custom Prompt Templates

Expand **Edit Prompts** on any AI service to customize system, user, and single-word dictionary prompts using template variables: `{text}`, `{from}`, `{to}`, `{from_zh}`, `{to_zh}`.

You can add multiple instances of the same provider (e.g., one **Grok (xAI)** instance set to *Translate* and another set to *Explain* on manual trigger — API keys are reused automatically per provider).

## Smart Text Selection Pipeline

To maximize reliability across macOS and Windows apps, Coc tries capture strategies in priority order:

1. **Native Accessibility / UI Automation**: Reads selection directly via macOS Accessibility APIs (including Chromium/Electron/Safari `AXWebArea`) or Windows UI Automation (`TextPattern`) + Win32 Edit APIs — zero clipboard impact.
2. **Terminal TUI Clipboard Watcher**: Supports terminal TUIs (Claude Code, vim/tmux mouse mode) that draw custom selections and copy to clipboard (single-use consumption within 60 seconds while in the same terminal).
3. **Menu Copy (macOS)** & **Keyboard Copy Fallback**: Saves and restores your original clipboard (text, HTML, RTF, files, images) immediately after reading.

## Architecture

Both platforms share a clean, unidirectional layered architecture with unit test suites across all modules:

```text
macOS (SwiftPM)                      Windows (.NET 8 / WPF)
Coc (App Entry)                      Coc.App (WPF Entry & UI)
 ├── CocUI                           ├── Coc.System   (Win32 hotkeys, UIA, WinRT OCR/TTS)
 ├── CocSystem                       ├── Coc.Services (ITranslationProvider, SSE, Prompts)
 ├── CocServices                     └── Coc.Core     (Models, Presets, Detection, Storage)
 └── CocCore
```

- **Core** (`Sources/CocCore`, `windows/src/Coc.Core`): Pure domain models, language detection, text preprocessing (`camelCase`/`snake_case` splitting, PDF line-break merging), provider/prompt presets, and atomic debounced JSON storage.
- **Services** (`Sources/CocServices`, `windows/src/Coc.Services`): Protocol-based `TranslationProvider` / `TranslatorHub`, injectable HTTP/SSE streaming clients, and prompt rendering.
- **System** (`Sources/CocSystem`, `windows/src/Coc.System`): OS-level text selection, global hotkeys, clipboard watcher/snapshot, multi-display screenshot capture, native OCR, and TTS.
- **Tests** (`Tests/CocTests`, `windows/tests/Coc.Tests`): Unit tests covering Core, Services, System, and UI layers, plus headless `--selftest` CLI diagnostics.

## Build & Run

### macOS

Requires **Xcode Command Line Tools**:

```bash
./scripts/build.sh            # Build dist/Coc.app (auto-creates a stable local signing cert)
./scripts/build.sh --install  # Install to /Applications and launch
```

Self-test and unit tests:

```bash
.build/release/Coc --selftest # Headless diagnostics for text processing, detection & providers
swift test                    # Run SwiftPM unit test suite
```

### Windows

Requires Windows 10 (19041+) / Windows 11 and **.NET 8 SDK**. See [`windows/README.md`](windows/README.md) for full details.

```powershell
# Build Release -> windows/dist/Coc-win-x64/Coc.exe
powershell -ExecutionPolicy Bypass -File .\windows\scripts\build.ps1

# Build, run xUnit tests, and execute headless --selftest
powershell -ExecutionPolicy Bypass -File .\windows\scripts\build.ps1 -Test -SelfTest

# Publish self-contained single-file executable
powershell -ExecutionPolicy Bypass -File .\windows\scripts\build.ps1 -SelfContained
```

## Quick Start with Grok (xAI)

1. Launch **Coc** and open **Settings → Services**.
2. Click **Add** → select **Grok (xAI)** (pre-configured with `https://api.x.ai/v1`).
3. Paste your xAI API key, pick a model (e.g., `grok-4.20-0309-non-reasoning` for low-latency translation or `grok-4.7` for deep explanations), and enable the service.
4. Select any text and press `⌥D` (macOS) or `Alt+D` (Windows).
