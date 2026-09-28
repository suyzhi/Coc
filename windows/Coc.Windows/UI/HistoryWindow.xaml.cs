using System.IO;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using Coc.Core;
using Coc.Platform;
using Microsoft.Win32;

namespace Coc.UI;

public partial class HistoryWindow : Window
{
    public static HistoryWindow Shared { get; } = new();

    private HistoryWindow()
    {
        InitializeComponent();
        Refresh();
        HistoryStore.Shared.Items.CollectionChanged += (_, _) => Refresh();
    }

    public void ShowAndActivate()
    {
        Refresh();
        if (!IsVisible) Show();
        Activate();
        if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal;
    }

    private void Refresh()
    {
        var query = SearchBox?.Text?.Trim() ?? "";
        var favOnly = FavOnly?.IsChecked == true;
        var list = HistoryStore.Shared.Items
            .Where(i => !favOnly || i.Favorite)
            .Where(i => query.Length == 0
                        || i.Source.Contains(query, StringComparison.OrdinalIgnoreCase)
                        || i.Results.Any(r => r.Text.Contains(query, StringComparison.OrdinalIgnoreCase)))
            .ToList();

        List.ItemsSource = list;
        if (Status is not null)
            Status.Text = $"共 {HistoryStore.Shared.Items.Count} 条，收藏 {HistoryStore.Shared.Items.Count(i => i.Favorite)} 条；当前显示 {list.Count} 条。双击可重新翻译。";
    }

    private void Search_Changed(object sender, TextChangedEventArgs e) => Refresh();

    private void Filter_Changed(object sender, RoutedEventArgs e) => Refresh();

    private void ToggleFavorite_Click(object sender, RoutedEventArgs e)
    {
        if ((sender as FrameworkElement)?.DataContext is not HistoryItem item) return;
        HistoryStore.Shared.ToggleFavorite(item.Id);
        Refresh();
    }

    private void List_MouseDoubleClick(object sender, MouseButtonEventArgs e)
    {
        if (List.SelectedItem is not HistoryItem item) return;
        TranslateWindow.Shared.ShowPanel(item.Source, TranslateMode.History);
    }

    private void DeleteSelected_Click(object sender, RoutedEventArgs e)
    {
        var ids = List.SelectedItems.Cast<HistoryItem>().Select(i => i.Id).ToList();
        if (ids.Count == 0) { MessageBox.Show(this, "请先选中要删除的记录。", "Coc", MessageBoxButton.OK, MessageBoxImage.Information); return; }
        HistoryStore.Shared.Delete(ids);
        Refresh();
    }

    private void Clear_Click(object sender, RoutedEventArgs e)
    {
        var keep = MessageBox.Show(this, "是否保留收藏记录？\n\n是 = 只清空未收藏\n否 = 全部清空", "清空历史记录",
            MessageBoxButton.YesNoCancel, MessageBoxImage.Question);
        if (keep == MessageBoxResult.Cancel) return;
        HistoryStore.Shared.Clear(keepFavorites: keep == MessageBoxResult.Yes);
        Refresh();
    }

    private void ExportMd_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new SaveFileDialog
        {
            Filter = "Markdown|*.md",
            FileName = $"Coc 翻译记录 {DateTime.Now:yyyyMMdd-HHmm}.md",
        };
        if (dlg.ShowDialog(this) != true) return;
        File.WriteAllText(dlg.FileName, HistoryStore.ExportMarkdown(CurrentList()));
        OpenFile(dlg.FileName);
    }

    private void ExportJson_Click(object sender, RoutedEventArgs e)
    {
        var dlg = new SaveFileDialog
        {
            Filter = "JSON|*.json",
            FileName = $"Coc 翻译记录 {DateTime.Now:yyyyMMdd-HHmm}.json",
        };
        if (dlg.ShowDialog(this) != true) return;
        File.WriteAllText(dlg.FileName, JsonSerializer.Serialize(CurrentList(), Json.PrettyOptions));
        OpenFile(dlg.FileName);
    }

    private List<HistoryItem> CurrentList() => List.ItemsSource?.Cast<HistoryItem>().ToList() ?? [];

    private static void OpenFile(string path)
    {
        try { System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo(path) { UseShellExecute = true }); }
        catch (Exception ex) { Log.Warn("打开导出文件失败：" + ex.Message); }
    }
}
