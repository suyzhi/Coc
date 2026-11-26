namespace Coc.Core.Models;

/// <summary>提示词预设（翻译 / 词典 / 解释 / 润色 / 总结）。</summary>
public sealed record PromptPreset(string Id, string Title, string System, string User, string Summary)
{
    public static readonly PromptPreset Translate = new(
        "translate",
        "翻译",
        "You are a professional translation engine. Translate faithfully and fluently, keep the original formatting (line breaks, lists, markdown, code). Output only the translation, without any explanation, quotes or notes.",
        "Translate the following text from {from} to {to}:\n\n{text}",
        "忠实翻译原文；选中单个单词时自动给出词典式释义。");

    public static readonly PromptPreset Dictionary = new(
        "dictionary",
        "词典",
        Translate.System,
        "你是一本精炼的双语词典。请为下面的单词或短语给出（使用{to}解释）：\n1. 音标（如适用）\n2. 词性与常用释义（按常用程度排列）\n3. 2 个简短例句及翻译\n4. 常见搭配或近义词\n保持简洁，不要寒暄。\n\n{text}",
        "给出音标、释义、例句和常见搭配，适合查词。");

    public static readonly PromptPreset Explain = new(
        "explain",
        "解释",
        "你是一位博学、耐心的讲解者，擅长用通俗易懂的语言解释概念、术语、代码和句子。",
        "请用{to}解释下面这段内容的含义；如果是专业术语，说明其背景和用法；如果是代码，说明它做了什么。回答简洁、有条理：\n\n{text}",
        "用通俗语言解释概念、术语、句子或代码。");

    public static readonly PromptPreset Polish = new(
        "polish",
        "润色",
        "You are an expert editor.",
        "请润色下面的文本，使其更地道、流畅、专业，保持原语言与原意，只输出润色后的结果：\n\n{text}",
        "润色原文，使其更地道、流畅（保持原语言）。");

    public static readonly PromptPreset Summarize = new(
        "summarize",
        "总结",
        "You are a concise summarizer.",
        "请用{to}总结下面内容的要点（3~5 条）：\n\n{text}",
        "总结要点，适合长文。");

    public static readonly IReadOnlyList<PromptPreset> All =
        [Translate, Dictionary, Explain, Polish, Summarize];

    public static PromptPreset? Match(ServiceConfig cfg) =>
        All.FirstOrDefault(p => p.System == cfg.SystemPrompt && p.User == cfg.UserPrompt);
}
