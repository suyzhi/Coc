using System.Text.Encodings.Web;
using System.Text.Json;

namespace Coc.Core.Storage;

/// <summary>
/// 负责本地 JSON 文件的防抖异步保存与原子写入。
/// </summary>
public sealed class DebouncedJsonStorage<T> : IDisposable where T : class
{
    public string FilePath { get; }
    private readonly TimeSpan _delay;
    private readonly JsonSerializerOptions _options;
    private readonly object _gate = new();
    private CancellationTokenSource? _pendingCts;

    public static JsonSerializerOptions DefaultOptions(bool indented = true) => new()
    {
        WriteIndented = indented,
        PropertyNameCaseInsensitive = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping
    };

    public DebouncedJsonStorage(string filePath, TimeSpan delay, JsonSerializerOptions? options = null)
    {
        FilePath = filePath;
        _delay = delay;
        _options = options ?? DefaultOptions(indented: true);
    }

    public T? Load()
    {
        try
        {
            if (!File.Exists(FilePath)) return null;
            var json = File.ReadAllText(FilePath);
            return JsonSerializer.Deserialize<T>(json, _options);
        }
        catch
        {
            return null;
        }
    }

    public void ScheduleSave(Func<T> valueProvider)
    {
        CancellationToken token;
        lock (_gate)
        {
            _pendingCts?.Cancel();
            _pendingCts?.Dispose();
            _pendingCts = new CancellationTokenSource();
            token = _pendingCts.Token;
        }

        _ = Task.Run(async () =>
        {
            try
            {
                await Task.Delay(_delay, token).ConfigureAwait(false);
                if (!token.IsCancellationRequested)
                {
                    SaveNow(valueProvider());
                }
            }
            catch (OperationCanceledException)
            {
            }
            catch
            {
            }
        }, token);
    }

    public void SaveNow(T value)
    {
        lock (_gate)
        {
            _pendingCts?.Cancel();
            _pendingCts?.Dispose();
            _pendingCts = null;
        }

        try
        {
            Write(value, FilePath);
        }
        catch
        {
        }
    }

    public void Write(T value, string targetPath)
    {
        var dir = Path.GetDirectoryName(targetPath);
        if (!string.IsNullOrEmpty(dir))
        {
            Directory.CreateDirectory(dir);
        }

        var json = JsonSerializer.Serialize(value, _options);
        var tempPath = targetPath + $".{Guid.NewGuid():N}.tmp";
        File.WriteAllText(tempPath, json);
        File.Move(tempPath, targetPath, overwrite: true);
    }

    public T Read(string sourcePath)
    {
        var json = File.ReadAllText(sourcePath);
        return JsonSerializer.Deserialize<T>(json, _options)
            ?? throw new InvalidDataException("配置文件格式无效");
    }

    public void Dispose()
    {
        lock (_gate)
        {
            _pendingCts?.Cancel();
            _pendingCts?.Dispose();
            _pendingCts = null;
        }
    }
}
