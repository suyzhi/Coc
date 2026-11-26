using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using Coc.App.Components;
using Coc.App.Theme;
using Coc.Core.Languages;
using Coc.Core.Models;
using Coc.Core.Storage;
using Coc.Platform.Clipboard;
using Coc.Platform.System;
using Microsoft.Win32;
using Brushes = System.Windows.Media.Brushes;
using Button = System.Windows.Controls.Button;
using ContextMenu = System.Windows.Controls.ContextMenu;
using HorizontalAlignment = System.Windows.HorizontalAlignment;
using KeyEventArgs = System.Windows.Input.KeyEventArgs;
using ListBox = System.Windows.Controls.ListBox;
using MenuItem = System.Windows.Controls.MenuItem;
using Orientation = System.Windows.Controls.Orientation;
using RichTextBox = System.Windows.Controls.RichTextBox;

namespace Coc.App.History;

/// <summary>翻译历史记录与收藏浏览窗口（搜索、筛选、多选删除、重新翻译、导出 Markdown / JSON）。</summary>
public sealed class HistoryWindow : Window
{
    private readonly Action<HistoryItem> _onRetranslate;
    private readonly TextBox _searchBox;
    private readonly ListBox _listBox;
    private readonly TextBlock _countLabel;
    private readonly ContentControl _detailHost;
    private readonly Button _allFilterBtn;
    private readonly Button _favFilterBtn;

    private bool _favoritesOnly;
    private List<HistoryItem> _filtered = [];

    public HistoryWindow(Action<HistoryItem> onRetranslate)
    {
        _onRetranslate = onRetranslate;

        Title = "历史记录与收藏";
        Icon = AppIconFactory.CreateImageSource(64);
        Width = 860;
        Height = 560;
        MinWidth = 720;
        MinHeight = 460;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Background = ThemePalette.WindowBackground;

        SourceInitialized += (_, _) => WindowsTheme.ApplyStandardChrome(this);

        // 左栏顶部：搜索框 + 全部/收藏过滤
        _searchBox = UiControls.StyledTextBox("", "搜索原文或译文");
        var searchPlaceholder = new TextBlock
        {
            Text = "🔍 搜索原文或译文",
            FontSize = 12,
            Foreground = ThemePalette.TertiaryText,
            IsHitTestVisible = false,
            VerticalAlignment = VerticalAlignment.Center,
            Margin = new Thickness(9, 0, 0, 0)
        };
        _searchBox.TextChanged += (_, _) =>
        {
            searchPlaceholder.Visibility = string.IsNullOrEmpty(_searchBox.Text) ? Visibility.Visible : Visibility.Collapsed;
            RefreshList();
        };
        var searchHost = new Grid { Margin = new Thickness(0, 0, 8, 0) };
        searchHost.Children.Add(_searchBox);
        searchHost.Children.Add(searchPlaceholder);

        _allFilterBtn = UiControls.PillButton("全部", () => { _favoritesOnly = false; RefreshFilterButtons(); RefreshList(); }, padding: new Thickness(10, 4, 10, 4), cornerRadius: 9);
        _favFilterBtn = UiControls.PillButton("收藏", () => { _favoritesOnly = true; RefreshFilterButtons(); RefreshList(); }, padding: new Thickness(10, 4, 10, 4), cornerRadius: 9);
        _favFilterBtn.Margin = new Thickness(4, 0, 0, 0);

        var filterRow = new Grid { Margin = new Thickness(10, 10, 10, 10) };
        filterRow.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        filterRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        filterRow.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(searchHost, 0);
        Grid.SetColumn(_allFilterBtn, 1);
        Grid.SetColumn(_favFilterBtn, 2);
        filterRow.Children.Add(searchHost);
        filterRow.Children.Add(_allFilterBtn);
        filterRow.Children.Add(_favFilterBtn);

        _listBox = new ListBox
        {
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            SelectionMode = SelectionMode.Extended,
            HorizontalContentAlignment = HorizontalAlignment.Stretch
        };
        _listBox.SelectionChanged += (_, _) => RefreshDetail();
        _listBox.KeyDown += OnListKeyDown;

        _countLabel = new TextBlock
        {
            FontSize = 11.5,
            Foreground = ThemePalette.SecondaryText,
            VerticalAlignment = VerticalAlignment.Center
        };

        var exportMdBtn = UiControls.PillButton("导出 MD", () => Export(markdown: true), padding: new Thickness(9, 4, 9, 4), cornerRadius: 9);
        exportMdBtn.Margin = new Thickness(0, 0, 6, 0);
        var exportJsonBtn = UiControls.PillButton("导出 JSON", () => Export(markdown: false), padding: new Thickness(9, 4, 9, 4), cornerRadius: 9);

        var bottomBar = new Grid { Margin = new Thickness(12, 8, 12, 8) };
        bottomBar.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        bottomBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        bottomBar.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
        Grid.SetColumn(_countLabel, 0);
        Grid.SetColumn(exportMdBtn, 1);
        Grid.SetColumn(exportJsonBtn, 2);
        bottomBar.Children.Add(_countLabel);
        bottomBar.Children.Add(exportMdBtn);
        bottomBar.Children.Add(exportJsonBtn);

        var leftGrid = new Grid();
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        leftGrid.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        var d1 = UiControls.OpticalHairline();
        var d2 = UiControls.OpticalHairline();
        Grid.SetRow(filterRow, 0);
        Grid.SetRow(d1, 1);
        Grid.SetRow(_listBox, 2);
        Grid.SetRow(d2, 3);
        Grid.SetRow(bottomBar, 4);
        leftGrid.Children.Add(filterRow);
        leftGrid.Children.Add(d1);
        leftGrid.Children.Add(_listBox);
        leftGrid.Children.Add(d2);
        leftGrid.Children.Add(bottomBar);

        var leftPane = new Border
        {
            Background = ThemePalette.SidebarBackground,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(0, 0, 1, 0),
            Child = leftGrid
        };

        _detailHost = new ContentControl();

        var mainGrid = new Grid();
        mainGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(320), MinWidth = 260 });
        mainGrid.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        Grid.SetColumn(leftPane, 0);
        Grid.SetColumn(_detailHost, 1);
        mainGrid.Children.Add(leftPane);
        mainGrid.Children.Add(_detailHost);
        Content = mainGrid;

        HistoryStore.Shared.Changed += () => Dispatcher.BeginInvoke(RefreshList);

        RefreshFilterButtons();
        RefreshList();
    }

    private void RefreshFilterButtons()
    {
        StyleFilterBtn(_allFilterBtn, !_favoritesOnly);
        StyleFilterBtn(_favFilterBtn, _favoritesOnly);
    }

    private static void StyleFilterBtn(Button btn, bool active)
    {
        if (btn.Content is Border b && b.Child is TextBlock tb)
        {
            b.Background = active ? ThemePalette.AccentGradient : ThemePalette.SubtleFill;
            tb.Foreground = active ? Brushes.White : ThemePalette.PrimaryText;
        }
    }

    private void RefreshList()
    {
        var prevSelected = _listBox.SelectedItems.Cast<ListBoxItem>().Select(i => (Guid)i.Tag).ToHashSet();
        var q = _searchBox.Text.Trim();

        _filtered = HistoryStore.Shared.Items.Where(item =>
            (!_favoritesOnly || item.Favorite) &&
            (string.IsNullOrEmpty(q) ||
             item.Source.Contains(q, StringComparison.OrdinalIgnoreCase) ||
             item.Results.Any(r => r.Text.Contains(q, StringComparison.OrdinalIgnoreCase)))).ToList();

        _listBox.Items.Clear();
        foreach (var item in _filtered)
        {
            var captured = item;
            var stack = new StackPanel { Margin = new Thickness(6, 5, 6, 5) };

            var titleLine = new TextBlock
            {
                Text = (captured.Favorite ? "★ " : "") + captured.Source.Replace('\n', ' '),
                FontSize = 13,
                FontWeight = FontWeights.Medium,
                Foreground = ThemePalette.PrimaryText,
                TextTrimming = TextTrimming.CharacterEllipsis
            };
            var previewLine = new TextBlock
            {
                Text = (captured.Results.FirstOrDefault()?.Text ?? "").Replace('\n', ' '),
                FontSize = 11.5,
                Foreground = ThemePalette.SecondaryText,
                TextTrimming = TextTrimming.CharacterEllipsis,
                Margin = new Thickness(0, 2, 0, 2)
            };
            var metaLine = new TextBlock
            {
                Text = $"{captured.Date.ToLocalTime():MM-dd HH:mm} · {captured.From.DisplayName()} → {captured.To.DisplayName()}",
                FontSize = 10.5,
                Foreground = ThemePalette.TertiaryText
            };

            stack.Children.Add(titleLine);
            stack.Children.Add(previewLine);
            stack.Children.Add(metaLine);

            var menu = new ContextMenu();
            var favMenu = new MenuItem { Header = captured.Favorite ? "取消收藏" : "收藏" };
            favMenu.Click += (_, _) => HistoryStore.Shared.ToggleFavorite(captured.Id);
            var openMenu = new MenuItem { Header = "在翻译窗口中打开" };
            openMenu.Click += (_, _) => _onRetranslate(captured);
            var copyMenu = new MenuItem { Header = "复制原文" };
            copyMenu.Click += (_, _) => { ClipboardService.Copy(captured.Source); Toast.Show("已复制原文"); };
            var delMenu = new MenuItem { Header = "删除" };
            delMenu.Click += (_, _) => HistoryStore.Shared.Delete([captured.Id]);
            menu.Items.Add(favMenu);
            menu.Items.Add(openMenu);
            menu.Items.Add(copyMenu);
            menu.Items.Add(new Separator());
            menu.Items.Add(delMenu);

            var lbi = new ListBoxItem
            {
                Tag = captured.Id,
                Content = stack,
                ContextMenu = menu,
                IsSelected = prevSelected.Contains(captured.Id)
            };
            _listBox.Items.Add(lbi);
        }

        _countLabel.Text = $"{_filtered.Count} 条";
        if (_listBox.SelectedItems.Count == 0 && _listBox.Items.Count > 0)
        {
            _listBox.SelectedIndex = 0;
        }
        RefreshDetail();
    }

    private void RefreshDetail()
    {
        var selectedIds = _listBox.SelectedItems.Cast<ListBoxItem>().Select(i => (Guid)i.Tag).ToList();

        if (selectedIds.Count == 1)
        {
            var item = _filtered.FirstOrDefault(x => x.Id == selectedIds[0]);
            if (item is null)
            {
                _detailHost.Content = null;
                return;
            }

            var stack = new StackPanel { Margin = new Thickness(18) };
            var header = new Grid { Margin = new Thickness(0, 0, 0, 14) };
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });
            header.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

            var meta = new TextBlock
            {
                Text = $"{item.Date.ToLocalTime():yyyy-MM-dd HH:mm}  ·  {item.From.DisplayName()} → {item.To.DisplayName()}",
                FontSize = 12,
                Foreground = ThemePalette.SecondaryText,
                VerticalAlignment = VerticalAlignment.Center
            };
            var favBtn = UiControls.PillButton(item.Favorite ? "★ 已收藏" : "☆ 收藏", () => HistoryStore.Shared.ToggleFavorite(item.Id));
            favBtn.Margin = new Thickness(0, 0, 8, 0);
            var reBtn = UiControls.PillButton("↻ 重新翻译", () => _onRetranslate(item), prominent: true);

            Grid.SetColumn(meta, 0);
            Grid.SetColumn(favBtn, 1);
            Grid.SetColumn(reBtn, 2);
            header.Children.Add(meta);
            header.Children.Add(favBtn);
            header.Children.Add(reBtn);
            stack.Children.Add(header);

            stack.Children.Add(BuildContentBlock("原文", item.Source, markdown: false));
            foreach (var r in item.Results)
            {
                stack.Children.Add(BuildContentBlock(r.Service, r.Text, markdown: true));
            }

            _detailHost.Content = new ScrollViewer { VerticalScrollBarVisibility = ScrollBarVisibility.Auto, Content = stack };
        }
        else if (selectedIds.Count > 1)
        {
            var panel = new StackPanel { HorizontalAlignment = HorizontalAlignment.Center, VerticalAlignment = VerticalAlignment.Center };
            panel.Children.Add(new TextBlock
            {
                Text = $"已选择 {selectedIds.Count} 条记录",
                FontSize = 14,
                Foreground = ThemePalette.SecondaryText,
                HorizontalAlignment = HorizontalAlignment.Center,
                Margin = new Thickness(0, 0, 0, 12)
            });
            panel.Children.Add(UiControls.PillButton("删除所选", () => HistoryStore.Shared.Delete(selectedIds), destructive: true));
            _detailHost.Content = panel;
        }
        else
        {
            _detailHost.Content = new TextBlock
            {
                Text = "选择一条记录查看详情",
                FontSize = 13.5,
                Foreground = ThemePalette.TertiaryText,
                HorizontalAlignment = HorizontalAlignment.Center,
                VerticalAlignment = VerticalAlignment.Center
            };
        }
    }

    private static Border BuildContentBlock(string title, string text, bool markdown)
    {
        var stack = new StackPanel();
        var top = new Grid { Margin = new Thickness(0, 0, 0, 6) };
        top.ColumnDefinitions.Add(new ColumnDefinition { Width = new GridLength(1, GridUnitType.Star) });
        top.ColumnDefinitions.Add(new ColumnDefinition { Width = GridLength.Auto });

        top.Children.Add(new TextBlock
        {
            Text = title,
            FontSize = 12,
            FontWeight = FontWeights.SemiBold,
            Foreground = ThemePalette.SecondaryText,
            VerticalAlignment = VerticalAlignment.Center
        });
        var copyBtn = UiControls.IconButton("⧉", () =>
        {
            ClipboardService.Copy(text);
            Toast.Show("已复制");
        }, "复制", size: 24, fontSize: 11.5);
        Grid.SetColumn(copyBtn, 1);
        top.Children.Add(copyBtn);
        stack.Children.Add(top);

        var rtb = new RichTextBox
        {
            IsReadOnly = true,
            Background = Brushes.Transparent,
            BorderThickness = new Thickness(0),
            Padding = new Thickness(0),
            Document = MarkdownRenderer.BuildDocument(
                text,
                markdown,
                14,
                FontWeights.Regular,
                ThemePalette.PrimaryText,
                ThemePalette.AccentBrush,
                ThemePalette.CodeBackground)
        };
        stack.Children.Add(rtb);

        return new Border
        {
            CornerRadius = new CornerRadius(11),
            Padding = new Thickness(13, 10, 13, 11),
            Margin = new Thickness(0, 0, 0, 12),
            Background = ThemePalette.CardSurface,
            BorderBrush = ThemePalette.CardBorder,
            BorderThickness = new Thickness(0.9),
            Child = stack
        };
    }

    private void OnListKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Delete && _listBox.SelectedItems.Count > 0)
        {
            var ids = _listBox.SelectedItems.Cast<ListBoxItem>().Select(i => (Guid)i.Tag).ToList();
            HistoryStore.Shared.Delete(ids);
            e.Handled = true;
        }
    }

    private void Export(bool markdown)
    {
        var selectedIds = _listBox.SelectedItems.Cast<ListBoxItem>().Select(i => (Guid)i.Tag).ToHashSet();
        var list = selectedIds.Count > 1 ? _filtered.Where(x => selectedIds.Contains(x.Id)).ToList() : _filtered;

        var dlg = new SaveFileDialog
        {
            FileName = markdown ? "Coc-history.md" : "Coc-history.json",
            Filter = markdown ? "Markdown (*.md)|*.md" : "JSON (*.json)|*.json"
        };
        if (dlg.ShowDialog() != true) return;

        try
        {
            if (markdown)
            {
                File.WriteAllText(dlg.FileName, HistoryStore.Shared.ExportMarkdown(list));
            }
            else
            {
                File.WriteAllBytes(dlg.FileName, HistoryStore.Shared.ExportJson(list));
            }
            Toast.Show($"已导出 {list.Count} 条");
        }
        catch (Exception ex)
        {
            Toast.Show($"导出失败：{ex.Message}", "error");
        }
    }
}
