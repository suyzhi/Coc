using System.Text.Json.Serialization;
using Coc.Core.Languages;

namespace Coc.Core.Models;

public sealed class HistoryItem
{
    public sealed class ResultItem
    {
        [JsonPropertyName("service")]
        public string Service { get; set; } = "";

        [JsonPropertyName("text")]
        public string Text { get; set; } = "";

        public ResultItem() { }

        public ResultItem(string service, string text)
        {
            Service = service;
            Text = text;
        }
    }

    [JsonPropertyName("id")]
    public Guid Id { get; set; } = Guid.NewGuid();

    [JsonPropertyName("date")]
    public DateTimeOffset Date { get; set; } = DateTimeOffset.Now;

    [JsonPropertyName("source")]
    public string Source { get; set; } = "";

    [JsonPropertyName("from")]
    public Language From { get; set; } = Language.Auto;

    [JsonPropertyName("to")]
    public Language To { get; set; } = Language.ZhHans;

    [JsonPropertyName("results")]
    public List<ResultItem> Results { get; set; } = [];

    [JsonPropertyName("favorite")]
    public bool Favorite { get; set; }

    [JsonPropertyName("mode")]
    public string Mode { get; set; } = "";
}
