using Coc.Core.Models;

namespace Coc.Services.Providers;

/// <summary>兼容从 macOS 导入的 Apple 离线翻译服务条目。</summary>
public sealed class AppleCompatTranslator : ITranslationProvider
{
    public Task StreamAsync(
        TranslateRequest request,
        ServiceConfig config,
        Action<TranslationEvent> emit,
        CancellationToken ct = default)
        => throw new TranslateException("Apple 系统离线翻译仅支持 macOS；在 Windows 端请启用 Microsoft / Bing 翻译、Google 翻译或 AI 服务");
}
