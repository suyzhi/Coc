using System.Runtime.CompilerServices;
using System.Threading.Channels;
using Coc.Core.Models;
using Coc.Services.Networking;
using Coc.Services.Providers;

namespace Coc.Services;

public sealed class DefaultTranslationClient : ITranslationClient
{
    public static DefaultTranslationClient Shared { get; } = new();

    private readonly IReadOnlyDictionary<ServiceType, ITranslationProvider> _providers;

    public DefaultTranslationClient(IReadOnlyDictionary<ServiceType, ITranslationProvider>? providers = null)
    {
        _providers = providers ?? BuildBuiltInProviders();
    }

    public static IReadOnlyDictionary<ServiceType, ITranslationProvider> BuildBuiltInProviders(HttpClient? http = null)
    {
        var client = http ?? HttpClientHelper.SharedClient;
        return new Dictionary<ServiceType, ITranslationProvider>
        {
            [ServiceType.Google] = new GoogleTranslator(client),
            [ServiceType.Bing] = new BingTranslator(client),
            [ServiceType.Apple] = new AppleCompatTranslator(),
            [ServiceType.DeepL] = new DeepLTranslator(client),
            [ServiceType.OpenAI] = new OpenAITranslator(client),
            [ServiceType.Claude] = new ClaudeTranslator(client)
        };
    }

    public ITranslationProvider GetProvider(ServiceType type)
    {
        if (_providers.TryGetValue(type, out var provider)) return provider;
        return type switch
        {
            ServiceType.Google => new GoogleTranslator(),
            ServiceType.Bing => new BingTranslator(),
            ServiceType.Apple => new AppleCompatTranslator(),
            ServiceType.DeepL => new DeepLTranslator(),
            ServiceType.OpenAI => new OpenAITranslator(),
            ServiceType.Claude => new ClaudeTranslator(),
            _ => new GoogleTranslator()
        };
    }

    public async IAsyncEnumerable<TranslationEvent> StreamAsync(
        ServiceConfig config,
        TranslateRequest request,
        [EnumeratorCancellation] CancellationToken ct = default)
    {
        var provider = GetProvider(config.Type);
        var channel = Channel.CreateUnbounded<TranslationEvent>(new UnboundedChannelOptions
        {
            SingleReader = true,
            SingleWriter = false
        });

        var producer = Task.Run(async () =>
        {
            try
            {
                await provider.StreamAsync(request, config, ev => channel.Writer.TryWrite(ev), ct).ConfigureAwait(false);
                channel.Writer.TryComplete();
            }
            catch (Exception ex)
            {
                channel.Writer.TryComplete(ex);
            }
        }, ct);

        await foreach (var ev in channel.Reader.ReadAllAsync(ct).ConfigureAwait(false))
        {
            yield return ev;
        }

        await producer.ConfigureAwait(false);
    }
}

public static class TranslatorHub
{
    public static ITranslationProvider GetProvider(ServiceType type) =>
        DefaultTranslationClient.Shared.GetProvider(type);

    public static IAsyncEnumerable<TranslationEvent> StreamAsync(
        ServiceConfig config,
        TranslateRequest request,
        CancellationToken ct = default) =>
        DefaultTranslationClient.Shared.StreamAsync(config, request, ct);

    public static Task<string> TranslateAsync(
        ServiceConfig config,
        TranslateRequest request,
        CancellationToken ct = default) =>
        DefaultTranslationClient.Shared.TranslateAsync(config, request, ct);
}
