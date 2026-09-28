using System.Collections.ObjectModel;
using System.IO;
using System.Text;
using System.Text.Json;

namespace Coc.Core;

public sealed class HistoryStore : ObservableBase
{
    public static HistoryStore Shared { get; } = new();

    public ObservableCollection<HistoryItem> Items { get; } = [];

    private System.Timers.Timer? _saveTimer;

    private HistoryStore() { }

    public void Load()
    {
        try
        {
            if (File.Exists(AppPaths.History))
            {
                var list = JsonSerializer.Deserialize<List<HistoryItem>>(File.ReadAllText(AppPaths.History), Json.Options);
                if (list is not null)
                    foreach (var item in list) Items.Add(item);
            }
        }
        catch (Exception ex) { Log.Warn("读取历史失败：" + ex.Message); }
    }

    /// <summary>新增或更新一条记录（同一次翻译流式完成后会多次更新同一 id）。</summary>
    public void Upsert(HistoryItem item)
    {
        var settings = AppSettings.Shared.Data;
        if (!settings.HistoryEnabled) return;

        var idx = IndexOf(item.Id);
        if (idx >= 0)
        {
            item.Favorite = Items[idx].Favorite;
            Items[idx] = item;
        }
        else
        {
            // 相同原文的旧记录移除（保留收藏状态），避免重复堆积
            var fav = item.Favorite;
            var dup = Items.ToList().FindIndex(x => x.Source == item.Source);
            if (dup >= 0)
            {
                fav = fav || Items[dup].Favorite;
                Items.RemoveAt(dup);
            }
            item.Favorite = fav;
            Items.Insert(0, item);
        }
        Trim(settings.HistoryLimit);
        ScheduleSave();
    }

    public void SetFavorite(Guid id, bool value)
    {
        var idx = IndexOf(id);
        if (idx < 0) return;
        Items[idx].Favorite = value;
        ScheduleSave();
    }

    public void ToggleFavorite(Guid id)
    {
        var idx = IndexOf(id);
        if (idx < 0) return;
        Items[idx].Favorite = !Items[idx].Favorite;
        ScheduleSave();
    }

    public void Delete(IEnumerable<Guid> ids)
    {
        var set = ids.ToHashSet();
        for (var i = Items.Count - 1; i >= 0; i--) if (set.Contains(Items[i].Id)) Items.RemoveAt(i);
        ScheduleSave();
    }

    public void Clear(bool keepFavorites)
    {
        for (var i = Items.Count - 1; i >= 0; i--)
            if (!keepFavorites || !Items[i].Favorite) Items.RemoveAt(i);
        ScheduleSave();
    }

    private int IndexOf(Guid id)
    {
        for (var i = 0; i < Items.Count; i++) if (Items[i].Id == id) return i;
        return -1;
    }

    private void Trim(int limit)
    {
        if (limit <= 0) limit = 1000;
        if (Items.Count <= limit) return;
        var overflow = Items.Count - limit;
        for (var i = Items.Count - 1; i >= 0 && overflow > 0; i--)
        {
            if (!Items[i].Favorite) { Items.RemoveAt(i); overflow--; }
        }
    }

    private void ScheduleSave()
    {
        _saveTimer?.Stop();
        _saveTimer?.Dispose();
        _saveTimer = new System.Timers.Timer(800) { AutoReset = false };
        _saveTimer.Elapsed += (_, _) => SaveNow();
        _saveTimer.Start();
        Raise(nameof(Items));
    }

    public void SaveNow()
    {
        try
        {
            File.WriteAllText(AppPaths.History, JsonSerializer.Serialize(Items.ToList(), Json.PrettyOptions));
        }
        catch (Exception ex) { Log.Warn("保存历史失败：" + ex.Message); }
    }

    public static string ExportMarkdown(IEnumerable<HistoryItem> list)
    {
        var sb = new StringBuilder();
        sb.Append("# Coc 翻译记录\n\n");
        foreach (var item in list)
        {
            sb.Append($"## {(item.Favorite ? "⭐️ " : "")}{item.Date:yyyy-MM-dd HH:mm}  {item.From.DisplayName()} → {item.To.DisplayName()}\n\n");
            foreach (var line in item.Source.Split('\n'))
                sb.Append("> ").Append(line).Append('\n');
            sb.Append('\n');
            foreach (var r in item.Results)
                sb.Append($"**{r.Service}**\n\n{r.Text}\n\n");
            sb.Append("---\n\n");
        }
        return sb.ToString();
    }
}
