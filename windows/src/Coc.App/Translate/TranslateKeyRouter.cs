using System.Windows.Input;

namespace Coc.App.Translate;

public enum TranslatePanelCommandKind
{
    Escape,
    SelectAdjacentService,
    CopyActiveResult,
    Close,
    TogglePin,
    RetryAll,
    ToggleFavorite,
    ClearInput,
    FocusInput,
    ToggleSplitCompare,
    OpenSettings,
    OpenHistory,
    CopyResult
}

public readonly record struct TranslatePanelCommand(TranslatePanelCommandKind Kind, int Parameter = 0)
{
    public static readonly TranslatePanelCommand Escape = new(TranslatePanelCommandKind.Escape);
    public static readonly TranslatePanelCommand CopyActiveResult = new(TranslatePanelCommandKind.CopyActiveResult);
    public static readonly TranslatePanelCommand Close = new(TranslatePanelCommandKind.Close);
    public static readonly TranslatePanelCommand TogglePin = new(TranslatePanelCommandKind.TogglePin);
    public static readonly TranslatePanelCommand RetryAll = new(TranslatePanelCommandKind.RetryAll);
    public static readonly TranslatePanelCommand ToggleFavorite = new(TranslatePanelCommandKind.ToggleFavorite);
    public static readonly TranslatePanelCommand ClearInput = new(TranslatePanelCommandKind.ClearInput);
    public static readonly TranslatePanelCommand FocusInput = new(TranslatePanelCommandKind.FocusInput);
    public static readonly TranslatePanelCommand ToggleSplitCompare = new(TranslatePanelCommandKind.ToggleSplitCompare);
    public static readonly TranslatePanelCommand OpenSettings = new(TranslatePanelCommandKind.OpenSettings);
    public static readonly TranslatePanelCommand OpenHistory = new(TranslatePanelCommandKind.OpenHistory);

    public static TranslatePanelCommand SelectAdjacentService(int delta) =>
        new(TranslatePanelCommandKind.SelectAdjacentService, delta);

    public static TranslatePanelCommand CopyResult(int index) =>
        new(TranslatePanelCommandKind.CopyResult, index);
}

/// <summary>翻译面板内支持的 Windows 本地快捷键解析器（Ctrl 对应 macOS ⌘）。</summary>
public static class TranslateKeyRouter
{
    public static TranslatePanelCommand? Resolve(Key key, ModifierKeys modifiers)
    {
        if (key == Key.Escape && modifiers == ModifierKeys.None)
            return TranslatePanelCommand.Escape;

        if (key == Key.Tab && modifiers == ModifierKeys.Control)
            return TranslatePanelCommand.SelectAdjacentService(1);

        if (key == Key.Tab && modifiers == (ModifierKeys.Control | ModifierKeys.Shift))
            return TranslatePanelCommand.SelectAdjacentService(-1);

        if (key == Key.C && modifiers == (ModifierKeys.Control | ModifierKeys.Shift))
            return TranslatePanelCommand.CopyActiveResult;

        if (modifiers != ModifierKeys.Control) return null;

        return key switch
        {
            Key.W => TranslatePanelCommand.Close,
            Key.P => TranslatePanelCommand.TogglePin,
            Key.R => TranslatePanelCommand.RetryAll,
            Key.S => TranslatePanelCommand.ToggleFavorite,
            Key.K => TranslatePanelCommand.ClearInput,
            Key.L => TranslatePanelCommand.FocusInput,
            Key.OemOpenBrackets => TranslatePanelCommand.SelectAdjacentService(-1),
            Key.OemCloseBrackets => TranslatePanelCommand.SelectAdjacentService(1),
            Key.OemPipe or Key.Oem5 => TranslatePanelCommand.ToggleSplitCompare,
            Key.OemComma => TranslatePanelCommand.OpenSettings,
            Key.Y => TranslatePanelCommand.OpenHistory,
            >= Key.D1 and <= Key.D9 => TranslatePanelCommand.CopyResult((int)key - (int)Key.D1),
            >= Key.NumPad1 and <= Key.NumPad9 => TranslatePanelCommand.CopyResult((int)key - (int)Key.NumPad1),
            _ => null
        };
    }
}
