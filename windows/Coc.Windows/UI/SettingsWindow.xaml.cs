using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using Coc.Core;
using Coc.Platform;
using Coc.Services;
using Microsoft.Win32;

namespace Coc.UI;

public sealed class HotkeyRow : ObservableBase
{
    private string _label = "";
    private string? _message;
    private bool _recording;

    public HotkeyAction Action { get; init; }
    public string Title => Action.Title();
    public string Detail => Action.Detail();

    public string Label { get => _label; set => Set(ref _label, value); }
    public string? Message { get => _message; set => Set(ref _message, value); }
    public bool Recording { get => _recording; set => Set(ref _recording, value); }
}

public sealed class OcrLangOption : ObservableBase
{
    private bool _isChecked;
    public Language Value { get; init; }
    public string Label { get; init; } = "";
    public bool IsChecked { get => _isChecked; set => Set(ref _isChecked, value); }
}

public partial class SettingsWindow : Window
{
    public static SettingsWindow Shared { get; } = new();

    private readonly List<HotkeyRow> _hotkeyRows = [];
    private readonly List<OcrLangOption> _ocrOptions = [];
    private HotkeyRow? _recordingRow;
    private ServiceConfig? _editing;
    private bool _loading;
    /// <summary>InitializeComponent 期间控件会触发 ValueChanged / SelectionChanged，
    /// 这时字段还没赋值完，必须等构造结束再响应。</summary>
    private bool _uiReady;

    private SettingsWindow()
    {
        InitializeComponent();
        BuildShortcutRows();
        BuildOcrOptions();
        BuildServiceAddMenu();

        ProviderCombo.ItemsSource = ProviderPreset.Ai;
        ProviderCombo.DisplayMemberPath = "Name";
        PurposeCombo.ItemsSource = PromptPreset.All;
        PurposeCombo.DisplayMemberPath = "Title";
        HistoryLimitCombo.ItemsSource = new[] { 200, 500, 1000, 3000, 10000 };
        WindowPosCombo.ItemsSource = WindowPositionInfo.All.Select(p => p.Title()).ToList();
        InputPosCombo.ItemsSource = WindowPositionInfo.All.Select(p => p.Title()).ToList();

        PrimaryLangCombo.ItemsSource = LangOptions.Build();
        SecondaryLangCombo.ItemsSource = LangOptions.Build();

        PreviewKeyDown += OnPreviewKeyDown;
        Loaded += (_, _) => Reload();
        _uiReady = true;
    }

    public void ShowAndActivate(string? tab = null)
    {
        if (!IsVisible) Show();
        Activate();
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
        if (tab is not null)
        {
            var index = tab switch { "general" => 0, "shortcuts" => 1, "services" => 2, "advanced" => 3, _ => -1 };
            if (index >= 0) Tabs.SelectedIndex = index;
        }
        Reload();
    }

    // ---------- 加载 / 保存 ----------

    private void Reload()
    {
        _loading = true;
        var d = AppSettings.Shared.Data;

        AutoStartCheck.IsChecked = AutoStart.IsEnabled;
        TrayClickCheck.IsChecked = d.StatusClickOpensInput;
        CloseOnDeactivateCheck.IsChecked = d.CloseOnDeactivate;
        AutoCopyCheck.IsChecked = d.AutoCopyFirstResult;
        KeepInputCheck.IsChecked = d.KeepInputOnReopen;

        LangOptions.Select(PrimaryLangCombo, d.PrimaryLanguage);
        LangOptions.Select(SecondaryLangCombo, d.SecondaryLanguage);

        WindowPosCombo.SelectedIndex = Array.IndexOf(WindowPositionInfo.All, d.WindowPosition);
        InputPosCombo.SelectedIndex = Array.IndexOf(WindowPositionInfo.All, d.InputWindowPosition);

        WidthSlider.Value = Math.Clamp(d.WindowWidth, 320, 900);
        HeightSlider.Value = Math.Clamp(d.MaxWindowHeight, 300, 1200);
        FontSlider.Value = Math.Clamp(d.FontSize, 11, 24);
        UpdateSliderText();

        CopyFallbackCheck.IsChecked = d.UseCopyFallback;
        TrimCheck.IsChecked = d.TrimWhitespace;
        SplitIdentifiersCheck.IsChecked = d.SplitIdentifiers;
        MergeLinesCheck.IsChecked = d.MergeLineBreaks;

        OcrMergeCheck.IsChecked = d.OcrMergeParagraphs;
        OcrHudCheck.IsChecked = d.OcrShowHud;
        foreach (var o in _ocrOptions) o.IsChecked = d.OcrLanguages.Contains(o.Value);

        HistoryEnabledCheck.IsChecked = d.HistoryEnabled;
        HistoryLimitCombo.SelectedItem = d.HistoryLimit;
        UpdateHistoryCount();

        DataPathText.Text = "数据目录：" + AppPaths.SupportDir;
        OcrAvailable.Text = "系统可用的 OCR 语言：" + OcrService.AvailableLanguages();
        AboutText.Text = "Coc 翻译 · Windows 版 " + (typeof(SettingsWindow).Assembly.GetName().Version?.ToString(3) ?? "1.1.0")
                         + "\n源自 macOS 原版（Swift + AppKit），在 Windows 上用 .NET 10 / WPF 重写："
                         + "托盘常驻、全局热键、UI Automation 划词、原生选区截图、Windows OCR、SAPI 朗读。";

        foreach (var row in _hotkeyRows) RefreshRow(row);

        RefreshServiceList();
        _loading = false;
    }

    private void UpdateSliderText()
    {
        if (WidthText is not null) WidthText.Text = ((int)WidthSlider.Value).ToString();
        if (HeightText is not null) HeightText.Text = ((int)HeightSlider.Value).ToString();
        if (FontText is not null) FontText.Text = ((int)FontSlider.Value).ToString();
    }

    private void UpdateHistoryCount()
    {
        HistoryCount.Text = $"{HistoryStore.Shared.Items.Count} 条，收藏 {HistoryStore.Shared.Items.Count(i => i.Favorite)} 条";
    }

    private void BuildShortcutRows()
    {
        foreach (var action in HotkeyActionInfo.All)
            _hotkeyRows.Add(new HotkeyRow { Action = action });
        HotkeyList.ItemsSource = _hotkeyRows;
    }

    private void RefreshRow(HotkeyRow row)
    {
        var combo = AppSettings.Shared.Combo(row.Action);
        row.Label = row.Recording ? "请按下快捷键…" : combo?.Display ?? "点击录制";
        if (HotkeyManager.Shared.Failures.Contains(row.Action) && !row.Recording)
            row.Message = "注册失败：可能已被系统或其他应用占用";
    }

    private void BuildOcrOptions()
    {
        foreach (var lang in Lang.Concrete)
        {
            if (lang.OcrCode() is null) continue;
            _ocrOptions.Add(new OcrLangOption { Value = lang, Label = lang.DisplayName() });
        }
        OcrLangList.ItemsSource = _ocrOptions;
    }

    private void BuildServiceAddMenu()
    {
        AddMenu.Items.Clear();
        var aiHeader = new MenuItem { Header = "AI 服务", IsEnabled = false };
        AddMenu.Items.Add(aiHeader);
        foreach (var preset in ProviderPreset.Ai)
        {
            var item = new MenuItem { Header = preset.Name };
            var captured = preset;
            item.Click += (_, _) => AddService(preset: captured);
            AddMenu.Items.Add(item);
        }
        AddMenu.Items.Add(new Separator());
        var transHeader = new MenuItem { Header = "翻译服务", IsEnabled = false };
        AddMenu.Items.Add(transHeader);
        foreach (var type in new[] { ServiceType.Google, ServiceType.Microsoft, ServiceType.DeepL })
        {
            var item = new MenuItem { Header = type.Title() };
            var captured = type;
            item.Click += (_, _) => AddService(type: captured);
            AddMenu.Items.Add(item);
        }
    }

    // ---------- 导航 ----------

    private void Tabs_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        if (!_uiReady || PageGeneral is null) return;
        var index = Tabs.SelectedIndex;
        PageGeneral.Visibility = index == 0 ? Visibility.Visible : Visibility.Collapsed;
        PageShortcuts.Visibility = index == 1 ? Visibility.Visible : Visibility.Collapsed;
        PageServices.Visibility = index == 2 ? Visibility.Visible : Visibility.Collapsed;
        PageAdvanced.Visibility = index == 3 ? Visibility.Visible : Visibility.Collapsed;
        if (index == 3) { UpdateHistoryCount(); }
        if (index == 2) { RefreshServiceList(); }
    }

    // ---------- 通用 ----------

    private void Setting_Changed(object sender, RoutedEventArgs e)
    {
        if (_loading) return;
        var d = AppSettings.Shared.Data;
        d.StatusClickOpensInput = TrayClickCheck.IsChecked == true;
        d.CloseOnDeactivate = CloseOnDeactivateCheck.IsChecked == true;
        d.AutoCopyFirstResult = AutoCopyCheck.IsChecked == true;
        d.KeepInputOnReopen = KeepInputCheck.IsChecked == true;
        d.UseCopyFallback = CopyFallbackCheck.IsChecked == true;
        d.TrimWhitespace = TrimCheck.IsChecked == true;
        d.SplitIdentifiers = SplitIdentifiersCheck.IsChecked == true;
        d.MergeLineBreaks = MergeLinesCheck.IsChecked == true;
        d.OcrMergeParagraphs = OcrMergeCheck.IsChecked == true;
        d.OcrShowHud = OcrHudCheck.IsChecked == true;
        d.HistoryEnabled = HistoryEnabledCheck.IsChecked == true;
    }

    private void AutoStart_Click(object sender, RoutedEventArgs e)
    {
        if (_loading) return;
        if (AutoStartCheck.IsChecked == true)
        {
            if (!AutoStart.Enable(out var error))
            {
                AutoStartCheck.IsChecked = false;
                MessageBox.Show(this, error ?? "设置失败", "开机自启", MessageBoxButton.OK, MessageBoxImage.Warning);
            }
        }
        else
        {
            AutoStart.Disable(out _);
        }
    }

    private void Language_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (_loading) return;
        AppSettings.Shared.Data.PrimaryLanguage = LangOptions.ValueOf(PrimaryLangCombo);
        AppSettings.Shared.Data.SecondaryLanguage = LangOptions.ValueOf(SecondaryLangCombo);
    }

    private void WindowPos_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (_loading) return;
        if (WindowPosCombo.SelectedIndex >= 0)
            AppSettings.Shared.Data.WindowPosition = WindowPositionInfo.All[WindowPosCombo.SelectedIndex];
        if (InputPosCombo.SelectedIndex >= 0)
            AppSettings.Shared.Data.InputWindowPosition = WindowPositionInfo.All[InputPosCombo.SelectedIndex];
    }

    private void Slider_Changed(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (!_uiReady) return;
        UpdateSliderText();
        if (_loading) return;
        var d = AppSettings.Shared.Data;
        d.WindowWidth = WidthSlider.Value;
        d.MaxWindowHeight = HeightSlider.Value;
        d.FontSize = FontSlider.Value;
    }

    // ---------- 快捷键 ----------

    private void Record_Click(object sender, RoutedEventArgs e)
    {
        if ((sender as FrameworkElement)?.DataContext is not HotkeyRow row) return;
        if (_recordingRow is not null)
        {
            _recordingRow.Recording = false;
            RefreshRow(_recordingRow);
        }
        _recordingRow = row;
        row.Recording = true;
        row.Message = null;
        row.Label = "请按下快捷键…";
        HotkeyManager.Shared.Suspend();
    }

    private void ClearHotkey_Click(object sender, RoutedEventArgs e)
    {
        if ((sender as FrameworkElement)?.DataContext is not HotkeyRow row) return;
        AppSettings.Shared.SetCombo(null, row.Action);
        HotkeyManager.Shared.Reload();
        RefreshRow(row);
    }

    private void OnPreviewKeyDown(object sender, KeyEventArgs e)
    {
        if (_recordingRow is null) return;
        e.Handled = true;

        var key = e.Key == Key.System ? e.SystemKey : e.Key;
        var vk = KeyInterop.VirtualKeyFromKey(key);
        var mods = 0;
        if ((Keyboard.Modifiers & ModifierKeys.Control) != 0) mods |= HotkeyModifiers.Control;
        if ((Keyboard.Modifiers & ModifierKeys.Alt) != 0) mods |= HotkeyModifiers.Alt;
        if ((Keyboard.Modifiers & ModifierKeys.Shift) != 0) mods |= HotkeyModifiers.Shift;
        if ((Keyboard.Modifiers & ModifierKeys.Windows) != 0) mods |= HotkeyModifiers.Win;

        var row = _recordingRow;

        if (key == Key.Escape && mods == 0) { StopRecording(); RefreshRow(row); return; }

        if ((key == Key.Back || key == Key.Delete) && mods == 0)
        {
            AppSettings.Shared.SetCombo(null, row.Action);
            StopRecording();
            HotkeyManager.Shared.Reload();
            RefreshRow(row);
            return;
        }

        if (!KeyNames.IsAcceptable(vk, mods))
        {
            row.Message = mods == HotkeyModifiers.Shift
                ? "仅 Shift 的组合会影响正常打字，请加上 Ctrl / Alt / Win"
                : "需要包含 Ctrl / Alt / Shift / Win 中的至少一个，或使用 F1~F12";
            return;
        }

        // 与其他动作冲突时，移除旧的绑定
        foreach (var other in HotkeyActionInfo.All)
        {
            if (other == row.Action) continue;
            var c = AppSettings.Shared.Combo(other);
            if (c is not null && c.Key == vk && c.Modifiers == mods)
            {
                AppSettings.Shared.SetCombo(null, other);
                foreach (var r in _hotkeyRows) if (r.Action == other) r.Message = "该快捷键已改绑到「" + row.Title + "」";
            }
        }

        var combo = new KeyCombo(vk, mods, KeyNames.Describe(vk, mods));
        AppSettings.Shared.SetCombo(combo, row.Action);
        StopRecording();
        HotkeyManager.Shared.Reload();
        RefreshRow(row);
        if (HotkeyManager.Shared.Failures.Contains(row.Action))
            row.Message = "注册失败：可能已被系统或其他应用占用";
    }

    private void StopRecording()
    {
        if (_recordingRow is not null) _recordingRow.Recording = false;
        _recordingRow = null;
        HotkeyManager.Shared.Resume();
    }

    // ---------- 服务 ----------

    private void RefreshServiceList()
    {
        var selectedId = _editing?.Id;
        ServiceList.ItemsSource = null;
        ServiceList.ItemsSource = AppSettings.Shared.Data.Services;
        var pick = selectedId is not null
            ? AppSettings.Shared.Data.Services.FirstOrDefault(s => s.Id == selectedId.Value)
            : null;
        // 默认选中第一个服务，右侧直接展示编辑器（与 macOS 版一致）
        ServiceList.SelectedItem = pick ?? AppSettings.Shared.Data.Services.FirstOrDefault();
    }

    private void ServiceList_SelectionChanged(object sender, SelectionChangedEventArgs e)
    {
        _editing = ServiceList.SelectedItem as ServiceConfig;
        LoadEditor();
    }

    private void ServiceEnabled_Click(object sender, RoutedEventArgs e)
    {
        AppSettings.Shared.Data.TouchServices();
    }

    private void AddService(ProviderPreset? preset = null, ServiceType? type = null)
    {
        ServiceConfig cfg;
        if (preset is not null)
        {
            cfg = ServiceConfig.MakeDefault(preset.Type);
            cfg.Name = preset.Id == "custom" ? "AI 服务" : preset.Name;
            cfg.BaseUrl = preset.BaseUrl;
            cfg.Model = preset.Model;
            cfg.Enabled = true;
            // 同一服务商已填过 Key 时直接复用
            var existing = AppSettings.Shared.Data.Services.FirstOrDefault(
                s => s.Type == preset.Type && s.BaseUrl == preset.BaseUrl && s.ApiKey.Length > 0);
            if (existing is not null) cfg.ApiKey = existing.ApiKey;
        }
        else
        {
            cfg = ServiceConfig.MakeDefault(type ?? ServiceType.Google);
            cfg.Enabled = true;
        }

        AppSettings.Shared.Data.Services.Add(cfg);
        AppSettings.Shared.Data.ServicesChanged();
        RefreshServiceList();
        ServiceList.SelectedItem = cfg;
    }

    private void AddService_Click(object sender, RoutedEventArgs e)
    {
        if (AddServiceButton.ContextMenu is { } menu)
        {
            menu.PlacementTarget = AddServiceButton;
            menu.IsOpen = true;
        }
    }

    private void DuplicateService_Click(object sender, RoutedEventArgs e)
    {
        if (_editing is null) return;
        var list = AppSettings.Shared.Data.Services;
        var index = list.IndexOf(_editing);
        if (index < 0) return;
        var copy = new ServiceConfig
        {
            Type = _editing.Type, Name = _editing.Name + " 副本", Enabled = _editing.Enabled,
            ManualTrigger = _editing.ManualTrigger, ApiKey = _editing.ApiKey, BaseUrl = _editing.BaseUrl,
            Model = _editing.Model, SystemPrompt = _editing.SystemPrompt, UserPrompt = _editing.UserPrompt,
            WordPrompt = _editing.WordPrompt, Temperature = _editing.Temperature,
            SendTemperature = _editing.SendTemperature, MaxTokens = _editing.MaxTokens,
            ExtraBody = _editing.ExtraBody, Region = _editing.Region,
        };
        list.Insert(index + 1, copy);
        AppSettings.Shared.Data.ServicesChanged();
        RefreshServiceList();
        ServiceList.SelectedItem = copy;
    }

    private void DeleteService_Click(object sender, RoutedEventArgs e)
    {
        if (_editing is null) return;
        var name = _editing.Name;
        if (MessageBox.Show(this, $"确定要删除服务「{name}」吗？", "删除服务",
                MessageBoxButton.OKCancel, MessageBoxImage.Question) != MessageBoxResult.OK) return;
        var list = AppSettings.Shared.Data.Services;
        list.Remove(_editing);
        _editing = null;
        AppSettings.Shared.Data.ServicesChanged();
        RefreshServiceList();
        LoadEditor();
    }

    private void LoadEditor()
    {
        _loading = true;
        if (_editing is null)
        {
            EditorPlaceholder.Visibility = Visibility.Visible;
            EditorForm.Visibility = Visibility.Collapsed;
            _loading = false;
            return;
        }

        EditorPlaceholder.Visibility = Visibility.Collapsed;
        EditorForm.Visibility = Visibility.Visible;

        var c = _editing;
        EditorTitle.Text = c.Name.Length > 0 ? c.Name : "服务";
        NameBox.Text = c.Name;
        KeyBox.Text = c.ApiKey;
        BaseUrlBox.Text = c.BaseUrl;
        ModelBox.Text = c.Model;
        RegionBox.Text = c.Region;
        MaxTokensBox.Text = c.MaxTokens.ToString();
        ExtraBodyBox.Text = c.ExtraBody;
        SystemPromptBox.Text = c.SystemPrompt;
        UserPromptBox.Text = c.UserPrompt;
        WordPromptBox.Text = c.WordPrompt;
        ManualTriggerCheck.IsChecked = c.ManualTrigger;
        SendTempCheck.IsChecked = c.SendTemperature;
        TempSlider.Value = Math.Clamp(c.Temperature, 0, 2);
        TempText.Text = c.Temperature.ToString("0.00");

        var isAi = c.Type.IsAi();
        ProviderRow.Visibility = isAi ? Visibility.Visible : Visibility.Collapsed;
        PurposeRow.Visibility = isAi ? Visibility.Visible : Visibility.Collapsed;
        ManualTriggerCheck.Visibility = isAi ? Visibility.Visible : Visibility.Collapsed;
        PromptCard.Visibility = isAi ? Visibility.Visible : Visibility.Collapsed;
        ExtraBodyRow.Visibility = c.Type == ServiceType.OpenAi ? Visibility.Visible : Visibility.Collapsed;
        RegionRow.Visibility = c.Type == ServiceType.Microsoft ? Visibility.Visible : Visibility.Collapsed;
        EndpointCard.Visibility = c.Type == ServiceType.Google ? Visibility.Collapsed : Visibility.Visible;

        // Google 无需 Key；DeepL / Claude / Microsoft 需要
        KeyBox.Visibility = c.Type == ServiceType.Google ? Visibility.Collapsed : Visibility.Visible;

        if (isAi)
        {
            var provider = ProviderPreset.Matching(c);
            ProviderCombo.SelectedItem = provider;
            var purpose = PromptPreset.Match(c);
            PurposeCombo.SelectedItem = purpose;
            PurposeSummary.Text = purpose?.Summary ?? "自定义提示词（与任何预设都不一致）";
        }
        else
        {
            TypeHint.Text = c.Type switch
            {
                ServiceType.Google => "Google 翻译使用免 Key 的网页接口，开箱可用。",
                ServiceType.Microsoft => "Microsoft 翻译（Azure Translator）需要订阅 Key；如果用了全球以外的区域，请填写 Region。",
                ServiceType.DeepL => "DeepL 免费版 Key 以「:fx」结尾，接口地址会自动切换到 api-free.deepl.com。",
                _ => "",
            };
        }
        TypeHint.Visibility = isAi ? Visibility.Collapsed : Visibility.Visible;

        _loading = false;
    }

    private void Service_Changed(object sender, TextChangedEventArgs e)
    {
        if (_loading || _editing is null) return;
        var c = _editing;
        c.Name = NameBox.Text;
        c.ApiKey = KeyBox.Text;
        c.BaseUrl = BaseUrlBox.Text;
        c.Model = ModelBox.Text;
        c.Region = RegionBox.Text;
        c.ExtraBody = ExtraBodyBox.Text;
        c.SystemPrompt = SystemPromptBox.Text;
        c.UserPrompt = UserPromptBox.Text;
        c.WordPrompt = WordPromptBox.Text;
        if (int.TryParse(MaxTokensBox.Text.Trim(), out var tokens) && tokens >= 0) c.MaxTokens = tokens;
        EditorTitle.Text = c.Name.Length > 0 ? c.Name : "服务";
        if (c.Type.IsAi())
        {
            var purpose = PromptPreset.Match(c);
            PurposeSummary.Text = purpose?.Summary ?? "自定义提示词（与任何预设都不一致）";
        }
        AppSettings.Shared.Data.TouchServices();
    }

    private void Provider_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (_loading || _editing is null || ProviderCombo.SelectedItem is not ProviderPreset preset) return;
        Purpose.ApplyProvider(_editing, preset);
        _loading = true;
        NameBox.Text = _editing.Name;
        BaseUrlBox.Text = _editing.BaseUrl;
        ModelBox.Text = _editing.Model;
        EditorTitle.Text = _editing.Name;
        _loading = false;
        AppSettings.Shared.Data.TouchServices();
        RefreshServiceList();
    }

    private void Purpose_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (_loading || _editing is null || PurposeCombo.SelectedItem is not PromptPreset preset) return;
        Purpose.ApplyPurpose(_editing, preset);
        _loading = true;
        NameBox.Text = _editing.Name;
        SystemPromptBox.Text = _editing.SystemPrompt;
        UserPromptBox.Text = _editing.UserPrompt;
        WordPromptBox.Text = _editing.WordPrompt;
        ManualTriggerCheck.IsChecked = _editing.ManualTrigger;
        EditorTitle.Text = _editing.Name;
        PurposeSummary.Text = preset.Summary;
        _loading = false;
        AppSettings.Shared.Data.TouchServices();
        RefreshServiceList();
    }

    private void Temp_Changed(object sender, RoutedPropertyChangedEventArgs<double> e)
    {
        if (!_uiReady || TempText is null) return;
        TempText.Text = TempSlider.Value.ToString("0.00");
        if (_loading || _editing is null) return;
        _editing.Temperature = TempSlider.Value;
        _editing.SendTemperature = SendTempCheck.IsChecked == true;
    }

    // ---------- 高级 ----------

    private void OcrLang_Click(object sender, RoutedEventArgs e)
    {
        if (_loading) return;
        var d = AppSettings.Shared.Data;
        var list = _ocrOptions.Where(o => o.IsChecked).Select(o => o.Value).ToList();
        d.OcrLanguages = list;
    }

    private void HistoryLimit_Changed(object sender, SelectionChangedEventArgs e)
    {
        if (_loading || HistoryLimitCombo.SelectedItem is not int limit) return;
        AppSettings.Shared.Data.HistoryLimit = limit;
    }

    private void OpenHistory_Click(object sender, RoutedEventArgs e) => HistoryWindow.Shared.ShowAndActivate();

    private void ClearHistory_Click(object sender, RoutedEventArgs e)
    {
        HistoryStore.Shared.Clear(keepFavorites: true);
        UpdateHistoryCount();
    }

    private void ExportSettings_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new SaveFileDialog { Filter = "JSON|*.json", FileName = "coc-settings.json" };
        if (dlg.ShowDialog(this) != true) return;
        try
        {
            AppSettings.Shared.ExportTo(dlg.FileName);
            Toast.Show("配置已导出", "check");
        }
        catch (Exception ex) { MessageBox.Show(this, ex.Message, "导出失败", MessageBoxButton.OK, MessageBoxImage.Warning); }
    }

    private void ImportSettings_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new OpenFileDialog { Filter = "JSON|*.json" };
        if (dlg.ShowDialog(this) != true) return;
        try
        {
            AppSettings.Shared.ImportFrom(dlg.FileName);
            HotkeyManager.Shared.Reload();
            Reload();
            TranslateWindow.Shared.ApplySettings();
            Toast.Show("配置已导入", "check");
        }
        catch (Exception ex) { MessageBox.Show(this, ex.Message, "导入失败", MessageBoxButton.OK, MessageBoxImage.Warning); }
    }

    private void OpenData_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(AppPaths.SupportDir) { UseShellExecute = true });
        }
        catch (Exception ex) { Log.Warn("打开数据目录失败：" + ex.Message); }
    }
}
