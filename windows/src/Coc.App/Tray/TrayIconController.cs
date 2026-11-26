using System.Drawing;
using System.Windows.Forms;
using Coc.App.AppShell;
using Coc.App.Theme;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Platform.Hotkey;

namespace Coc.App.Tray;

/// <summary>
/// Windows 系统托盘图标与右键菜单控制器：
/// 左键点击直接打开/收起输入翻译，右键显示完整功能菜单与快捷键状态。
/// </summary>
public sealed class TrayIconController : IDisposable
{
    private readonly WindowManager _windows;
    private readonly ActionCoordinator _actions;
    private readonly Action _onQuit;
    private NotifyIcon? _notifyIcon;
    private ContextMenuStrip? _menu;
    private Icon? _icon;

    public TrayIconController(WindowManager windows, ActionCoordinator actions, Action onQuit)
    {
        _windows = windows;
        _actions = actions;
        _onQuit = onQuit;
    }

    public void Setup()
    {
        _icon = AppIconFactory.CreateTrayIcon(32);
        _menu = new ContextMenuStrip();
        _menu.Opening += (_, _) => RebuildMenu();

        _notifyIcon = new NotifyIcon
        {
            Icon = _icon,
            Text = "Coc 翻译\n左键：输入翻译　右键：菜单",
            ContextMenuStrip = _menu,
            Visible = true
        };

        _notifyIcon.MouseUp += (_, e) =>
        {
            if (e.Button == MouseButtons.Left)
            {
                if (AppSettings.Shared.Data.StatusClickOpensInput)
                {
                    System.Windows.Application.Current.Dispatcher.BeginInvoke(() => _windows.ToggleInputWindow());
                }
                else
                {
                    ShowContextMenu();
                }
            }
        };
    }

    private void ShowContextMenu()
    {
        if (_notifyIcon is null || _menu is null) return;
        RebuildMenu();
        _menu.Show(Cursor.Position);
    }

    private void RebuildMenu()
    {
        if (_menu is null) return;
        _menu.Items.Clear();

        foreach (var action in HotkeyActionExtensions.All)
        {
            var captured = action;
            var combo = AppSettings.Shared.ComboFor(captured);
            var item = new ToolStripMenuItem(captured.Title())
            {
                ShortcutKeyDisplayString = combo?.Display ?? ""
            };
            item.Click += (_, _) =>
            {
                // 等待托盘菜单关闭、焦点回到原应用后再执行（划词需要）
                System.Windows.Application.Current.Dispatcher.BeginInvoke(async () =>
                {
                    await Task.Delay(140);
                    _actions.Perform(captured);
                });
            };
            _menu.Items.Add(item);
        }

        _menu.Items.Add(new ToolStripSeparator());

        var histItem = new ToolStripMenuItem("历史记录与收藏…");
        histItem.Click += (_, _) => System.Windows.Application.Current.Dispatcher.BeginInvoke(() => _windows.OpenHistory());
        _menu.Items.Add(histItem);

        var settingsItem = new ToolStripMenuItem("偏好设置…") { ShortcutKeyDisplayString = "Ctrl+," };
        settingsItem.Click += (_, _) => System.Windows.Application.Current.Dispatcher.BeginInvoke(() => _windows.OpenSettings());
        _menu.Items.Add(settingsItem);

        if (HotkeyManager.Shared.Failures.Count > 0)
        {
            _menu.Items.Add(new ToolStripSeparator());
            var names = string.Join("、", HotkeyManager.Shared.Failures.Select(a => a.Title()));
            var warn = new ToolStripMenuItem($"⚠ 快捷键被占用：{names}");
            warn.Click += (_, _) => System.Windows.Application.Current.Dispatcher.BeginInvoke(() => _windows.OpenSettings(SettingsTab.Shortcuts));
            _menu.Items.Add(warn);
        }

        _menu.Items.Add(new ToolStripSeparator());

        var quitItem = new ToolStripMenuItem("退出 Coc");
        quitItem.Click += (_, _) => System.Windows.Application.Current.Dispatcher.BeginInvoke(_onQuit);
        _menu.Items.Add(quitItem);
    }

    public void Dispose()
    {
        if (_notifyIcon is not null)
        {
            _notifyIcon.Visible = false;
            _notifyIcon.Dispose();
            _notifyIcon = null;
        }
        _menu?.Dispose();
        _menu = null;
        _icon?.Dispose();
        _icon = null;
    }
}
