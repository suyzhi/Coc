using System.Text;
using System.Text.Json;
using Coc.Core.Languages;
using Coc.Core.Models;

namespace Coc.Core.Storage;

public sealed class HistoryStore
{
    private static readonly Lazy<HistoryStore> LazyShared = new(() => new HistoryStore());
    public static HistoryStore Shared => LazyShared.Value;

    private readonly DebouncedJsonStorage<List<HistoryItem>> _storage;
    private readonly List<HistoryItem> _items;
    private readonly object _lock = new();

    public event Action? Changed;

    public IReadOnlyList<HistoryItem> Items
    {
        get
        {
            lock (_lock) return _items.ToList();
        }
    }

    public HistoryStore(string? storagePath = null)
    {
        _storage = new DebouncedJsonStorage<List<HistoryItem>>(
            storagePath ?? AppPaths.HistoryPath,
            TimeSpan.FromMilliseconds(800),
            DebouncedJsonStorage<List<HistoryItem>>.DefaultOptions(indented: false));

        _items = _storage.Load() ?? [];
    }

    public void Upsert(HistoryItem item)
    {
        var s = AppSettings.Shared.Data;
        Upsert(item, s.HistoryEnabled, s.HistoryLimit);
    }

    public void Upsert(HistoryItem item, bool enabled, int limit)
    {
        if (!enabled) return;
        lock (_lock)
        {
            var idx = _items.FindIndex(x => x.Id == item.Id);
            if (idx >= 0)
            {
                item.Favorite = _items[idx].Favorite;
                _items[idx] = item;
            }
            else
            {
                var fav = item.Favorite;
                var dup = _items.FindIndex(x => x.Source == item.Source);
                if (dup >= 0)
                {
                    fav = fav || _items[dup].Favorite;
                    _items.RemoveAt(dup);
                }
                item.Favorite = fav;
                _items.Insert(0, item);
            }
            TrimLocked(limit);
        }
        ScheduleSave();
        Changed?.Invoke();
    }

    public void ToggleFavorite(Guid id)
    {
        bool found;
        lock (_lock)
        {
            var idx = _items.FindIndex(x => x.Id == id);
            found = idx >= 0;
            if (found) _items[idx].Favorite = !_items[idx].Favorite;
        }
        if (found)
        {
            ScheduleSave();
            Changed?.Invoke();
        }
    }

    public void SetFavorite(Guid id, bool value)
    {
        bool found;
        lock (_lock)
        {
            var idx = _items.FindIndex(x => x.Id == id);
            found = idx >= 0;
            if (found) _items[idx].Favorite = value;
        }
        if (found)
        {
            ScheduleSave();
            Changed?.Invoke();
        }
    }

    public bool IsFavorite(Guid id)
    {
        lock (_lock) return _items.FirstOrDefault(x => x.Id == id)?.Favorite ?? false;
    }

    public void Delete(IEnumerable<Guid> ids)
    {
        var set = ids.ToHashSet();
        lock (_lock) _items.RemoveAll(x => set.Contains(x.Id));
        ScheduleSave();
        Changed?.Invoke();
    }

    public void Clear(bool keepFavorites)
    {
        lock (_lock) _items.RemoveAll(x => !keepFavorites || !x.Favorite);
        ScheduleSave();
        Changed?.Invoke();
    }

    private void TrimLocked(int limit)
    {
        if (_items.Count <= limit) return;
        var overflow = _items.Count - limit;
        for (var i = _items.Count - 1; i >= 0 && overflow > 0; i--)
        {
            if (!_items[i].Favorite)
            {
                _items.RemoveAt(i);
                overflow--;
            }
        }
    }

    private void ScheduleSave() => _storage.ScheduleSave(() =>
    {
        lock (_lock) return _items.ToList();
    });

    public void SaveNow()
    {
        List<HistoryItem> snapshot;
        lock (_lock) snapshot = _items.ToList();
        _storage.SaveNow(snapshot);
    }

    public string ExportMarkdown(IEnumerable<HistoryItem> list)
    {
        var sb = new StringBuilder();
        sb.AppendLine("# Coc 翻译记录");
        sb.AppendLine();
        foreach (var item in list)
        {
            var star = item.Favorite ? "⭐️ " : "";
            sb.AppendLine($"## {star}{item.Date.ToLocalTime():yyyy-MM-dd HH:mm}  {item.From.DisplayName()} → {item.To.DisplayName()}");
            sb.AppendLine();
            var lines = item.Source.Replace("\r\n", "\n").Split('\n');
            foreach (var line in lines) sb.AppendLine($"> {line}");
            sb.AppendLine();
            foreach (var r in item.Results)
            {
                sb.AppendLine($"**{r.Service}**");
                sb.AppendLine();
                sb.AppendLine(r.Text);
                sb.AppendLine();
            }
            sb.AppendLine("---");
            sb.AppendLine();
        }
        return sb.ToString();
    }

    public byte[] ExportJson(IEnumerable<HistoryItem> list)
    {
        var opts = DebouncedJsonStorage<List<HistoryItem>>.DefaultOptions(indented: true);
        return JsonSerializer.SerializeToUtf8Bytes(list.ToList(), opts);
    }
}
