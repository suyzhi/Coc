using Coc.Core.Languages;
using Coc.Core.Models;

namespace Coc.Services;

public static class PromptRenderer
{
    private static string SubstituteLanguageVariables(string template, TranslateRequest req)
    {
        var from = req.From == Language.Auto ? req.Detected : req.From;
        return template
            .Replace("{from}", from.PromptName())
            .Replace("{to}", req.To.PromptName())
            .Replace("{from_zh}", from.DisplayName())
            .Replace("{to_zh}", req.To.DisplayName());
    }

    public static string Render(string template, TranslateRequest req)
    {
        var result = SubstituteLanguageVariables(template, req);
        if (result.Contains("{text}", StringComparison.Ordinal))
        {
            return result.Replace("{text}", req.Text);
        }
        return result + "\n\n" + req.Text;
    }

    public static (string System, string User) Messages(ServiceConfig config, TranslateRequest req)
    {
        string template;
        if (req.IsWord && !string.IsNullOrWhiteSpace(config.WordPrompt))
        {
            template = config.WordPrompt;
        }
        else if (!string.IsNullOrWhiteSpace(config.UserPrompt))
        {
            template = config.UserPrompt;
        }
        else
        {
            template = PromptPreset.Translate.User;
        }

        var system = SubstituteLanguageVariables(config.SystemPrompt ?? "", req);
        return (system, Render(template, req));
    }
}
