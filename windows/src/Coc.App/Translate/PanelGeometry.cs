using System.Windows;
using Coc.Core.Storage;

namespace Coc.App.Translate;

/// <summary>透明舞台边距（四周留白，保证阴影与入场动画不被无边框窗口裁切）。</summary>
public readonly record struct StageInsets(double Horizontal, double Top, double Bottom)
{
    public static readonly StageInsets Translate = new(22, 18, 28);
}

/// <summary>
/// 翻译面板的纯几何计算模块（采用 Windows / WPF 左上角原点坐标系）。
/// </summary>
public static class PanelGeometry
{
    public const double MinCardWidth = 380;
    public const double MinContentHeight = 180;

    public static Size MinPanelSize(StageInsets? insets = null)
    {
        var i = insets ?? StageInsets.Translate;
        return new Size(MinCardWidth + i.Horizontal * 2, MinContentHeight + i.Top + i.Bottom);
    }

    public static double PanelWidth(double cardWidth, StageInsets? insets = null)
    {
        var i = insets ?? StageInsets.Translate;
        return Math.Max(MinCardWidth, cardWidth) + i.Horizontal * 2;
    }

    public static double CardWidth(double panelWidth, StageInsets? insets = null)
    {
        var i = insets ?? StageInsets.Translate;
        return Math.Max(MinCardWidth, panelWidth - i.Horizontal * 2);
    }

    /// <summary>保存可见卡片左上角坐标（DIP）。</summary>
    public static double[] VisibleOrigin(Rect panelFrame, StageInsets? insets = null)
    {
        var i = insets ?? StageInsets.Translate;
        return [panelFrame.Left + i.Horizontal, panelFrame.Top + i.Top];
    }

    public static Rect InitialFrame(
        double configuredWidth,
        double contentHeight,
        double maxWindowHeight,
        WindowPosition position,
        Point mouseLocation,
        Rect workArea,
        double[]? lastOrigin,
        StageInsets? insets = null)
    {
        var i = insets ?? StageInsets.Translate;
        var cardWidth = Math.Max(MinCardWidth, configuredWidth);
        var width = cardWidth + i.Horizontal * 2;
        var minH = MinContentHeight + i.Top + i.Bottom;
        var maxH = maxWindowHeight + i.Top + i.Bottom;
        var height = Math.Clamp(contentHeight, minH, maxH);

        Point visibleTopLeft;
        switch (position)
        {
            case WindowPosition.Mouse:
                visibleTopLeft = new Point(mouseLocation.X + 12, mouseLocation.Y + 14);
                break;
            case WindowPosition.Center:
                visibleTopLeft = new Point(workArea.Left + (workArea.Width - cardWidth) / 2, workArea.Top + workArea.Height * 0.16);
                break;
            case WindowPosition.Last:
                if (lastOrigin is { Length: 2 })
                    visibleTopLeft = new Point(lastOrigin[0], lastOrigin[1]);
                else
                    visibleTopLeft = new Point(workArea.Left + (workArea.Width - cardWidth) / 2, workArea.Top + workArea.Height * 0.16);
                break;
            default:
                visibleTopLeft = new Point(workArea.Left + (workArea.Width - cardWidth) / 2, workArea.Top + workArea.Height * 0.16);
                break;
        }

        var panelLeft = visibleTopLeft.X - i.Horizontal;
        var panelTop = visibleTopLeft.Y - i.Top;
        var frame = new Rect(panelLeft, panelTop, width, height);
        return ClampedFrame(frame, workArea, i);
    }

    public static Rect ClampedFrame(Rect frame, Rect workArea, StageInsets? insets = null)
    {
        var i = insets ?? StageInsets.Translate;
        var x = frame.X;
        var y = frame.Y;
        var w = frame.Width;
        var h = frame.Height;

        // 水平约束：保证可见卡片位于工作区内
        if (x + w - i.Horizontal > workArea.Right)
            x = workArea.Right - w + i.Horizontal - 4;
        if (x + i.Horizontal < workArea.Left)
            x = workArea.Left - i.Horizontal + 4;

        // 垂直约束：顶边不能超出上沿，底边超出时优先整体上移，仍不够则压缩高度
        if (y + i.Top < workArea.Top)
            y = workArea.Top - i.Top + 4;

        if (y + h - i.Bottom > workArea.Bottom)
        {
            y = workArea.Bottom - h + i.Bottom - 4;
            if (y + i.Top < workArea.Top)
            {
                y = workArea.Top - i.Top + 4;
                h = Math.Max(MinContentHeight + i.Top + i.Bottom, workArea.Height + i.Top + i.Bottom - 8);
            }
        }

        return new Rect(x, y, w, h);
    }

    /// <summary>内容高度变化时计算新窗口 frame，保持窗口顶边不动；高度变化不超过 1px 时返回 null。</summary>
    public static Rect? ResizedFrame(
        Rect currentFrame,
        double contentHeight,
        double maxWindowHeight,
        Rect? workArea,
        StageInsets? insets = null)
    {
        var i = insets ?? StageInsets.Translate;
        var maxH = maxWindowHeight + i.Top + i.Bottom;
        var minH = MinContentHeight + i.Top + i.Bottom;
        var target = Math.Round(Math.Clamp(contentHeight, minH, maxH));

        if (Math.Abs(currentFrame.Height - target) <= 1.0) return null;

        var x = currentFrame.X;
        var y = currentFrame.Y;
        var h = target;

        if (workArea is Rect wa && y + h - i.Bottom > wa.Bottom)
        {
            y = wa.Bottom - h + i.Bottom - 4;
            if (y + i.Top < wa.Top)
            {
                y = wa.Top - i.Top + 4;
                h = Math.Max(minH, wa.Bottom - y + i.Bottom - 4);
            }
        }

        return new Rect(x, y, currentFrame.Width, h);
    }
}
