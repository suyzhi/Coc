using System.Text.Json.Nodes;

namespace Coc.Services.Networking;

public static class SseParser
{
    /// <summary>逐行读取 SSE，回调每个 data 负载；返回 false 时提前结束。</summary>
    public static async Task ReadLinesAsync(
        Stream stream,
        Func<string, bool> onData,
        CancellationToken ct = default)
    {
        using var reader = new StreamReader(stream);
        while (!ct.IsCancellationRequested)
        {
            var line = await reader.ReadLineAsync(ct).ConfigureAwait(false);
            if (line is null) break;
            if (!line.StartsWith("data:", StringComparison.Ordinal)) continue;

            var payload = line[5..].Trim();
            if (payload == "[DONE]") break;
            if (!onData(payload)) break;
        }
    }

    public static JsonObject? ParseJsonObject(string? json)
    {
        if (string.IsNullOrWhiteSpace(json)) return null;
        try
        {
            return JsonNode.Parse(json) as JsonObject;
        }
        catch
        {
            return null;
        }
    }
}
