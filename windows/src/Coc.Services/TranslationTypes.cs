using System.Text;
using Coc.Core.Languages;
using Coc.Core.Models;

namespace Coc.Services;

public sealed record TranslateRequest(
    string Text,
    Language From,
    Language Detected,
    Language To,
    bool IsWord);

public enum TranslationEventKind
{
    Delta,
    Reasoning,
    Full
}

public sealed record TranslationEvent(TranslationEventKind Kind, string Text)
{
    public static TranslationEvent Delta(string text) => new(TranslationEventKind.Delta, text);
    public static TranslationEvent Reasoning(string text) => new(TranslationEventKind.Reasoning, text);
    public static TranslationEvent Full(string text) => new(TranslationEventKind.Full, text);
}

public sealed class TranslateException(string message, Exception? inner = null) : Exception(message, inner);

public interface ITranslationProvider
{
    Task StreamAsync(
        TranslateRequest request,
        ServiceConfig config,
        Action<TranslationEvent> emit,
        CancellationToken ct = default);
}

public interface ITranslationClient
{
    IAsyncEnumerable<TranslationEvent> StreamAsync(
        ServiceConfig config,
        TranslateRequest request,
        CancellationToken ct = default);
}

public static class TranslationClientExtensions
{
    /// <summary>非流式：收集完整结果（静默替换、连通性测试等场景使用）。</summary>
    public static async Task<string> TranslateAsync(
        this ITranslationClient client,
        ServiceConfig config,
        TranslateRequest request,
        CancellationToken ct = default)
    {
        var sb = new StringBuilder();
        await foreach (var ev in client.StreamAsync(config, request, ct).ConfigureAwait(false))
        {
            switch (ev.Kind)
            {
                case TranslationEventKind.Delta:
                    sb.Append(ev.Text);
                    break;
                case TranslationEventKind.Full:
                    sb.Clear();
                    sb.Append(ev.Text);
                    break;
                case TranslationEventKind.Reasoning:
                    break;
            }
        }
        return sb.ToString().Trim();
    }
}
