namespace Coc.Core.Models;

public enum TranslateMode
{
    Selection,
    Input,
    Screenshot,
    Clipboard,
    History
}

public static class TranslateModeExtensions
{
    public static string ToRawValue(this TranslateMode mode) => mode switch
    {
        TranslateMode.Selection => "selection",
        TranslateMode.Input => "input",
        TranslateMode.Screenshot => "screenshot",
        TranslateMode.Clipboard => "clipboard",
        TranslateMode.History => "history",
        _ => "input"
    };

    public static string Title(this TranslateMode mode) => mode switch
    {
        TranslateMode.Selection => "划词翻译",
        TranslateMode.Input => "输入翻译",
        TranslateMode.Screenshot => "截图翻译",
        TranslateMode.Clipboard => "剪贴板翻译",
        TranslateMode.History => "历史记录",
        _ => "输入翻译"
    };

    public static string ShortTitle(this TranslateMode mode) => mode switch
    {
        TranslateMode.Selection => "划词",
        TranslateMode.Input => "Coc",
        TranslateMode.Screenshot => "截图",
        TranslateMode.Clipboard => "剪贴板",
        TranslateMode.History => "历史",
        _ => "Coc"
    };
}
