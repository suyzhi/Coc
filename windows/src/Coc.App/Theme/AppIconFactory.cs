using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using DrawingLinearGradientBrush = System.Drawing.Drawing2D.LinearGradientBrush;
using DrawingPixelFormat = System.Drawing.Imaging.PixelFormat;

namespace Coc.App.Theme;

/// <summary>
/// 运行时矢量绘制 Coc 品牌图标（与 macOS make-icon.swift 完全一致的蓝紫渐变圆角方块 + 白色对话气泡 + “译”字），
/// 用于系统托盘图标、窗口标题栏图标与欢迎页徽标。
/// </summary>
public static class AppIconFactory
{
    public static Bitmap RenderBitmap(int size)
    {
        var bmp = new Bitmap(size, size, DrawingPixelFormat.Format32bppArgb);
        using var g = Graphics.FromImage(bmp);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        g.TextRenderingHint = global::System.Drawing.Text.TextRenderingHint.AntiAliasGridFit;
        g.Clear(global::System.Drawing.Color.Transparent);

        var s = (float)size;
        var inset = s * 0.06f;
        var rect = new RectangleF(inset, inset, s - inset * 2, s - inset * 2);
        var radius = rect.Width * 0.24f;

        using (var path = CreateRoundedRect(rect, radius))
        using (var grad = new DrawingLinearGradientBrush(
            rect,
            global::System.Drawing.Color.FromArgb(255, 92, 107, 250),
            global::System.Drawing.Color.FromArgb(255, 158, 84, 237),
            135f))
        {
            g.FillPath(grad, path);
        }

        // 白色对话气泡
        var bubbleRect = new RectangleF(
            rect.Left + rect.Width * 0.16f,
            rect.Top + rect.Height * 0.18f,
            rect.Width * 0.68f,
            rect.Height * 0.56f);
        using (var bubblePath = CreateRoundedRect(bubbleRect, rect.Width * 0.14f))
        using (var whiteBrush = new SolidBrush(global::System.Drawing.Color.FromArgb(248, 255, 255, 255)))
        {
            g.FillPath(whiteBrush, bubblePath);
            var tail = new[]
            {
                new PointF(rect.Left + rect.Width * 0.30f, rect.Top + rect.Height * 0.72f),
                new PointF(rect.Left + rect.Width * 0.24f, rect.Top + rect.Height * 0.87f),
                new PointF(rect.Left + rect.Width * 0.44f, rect.Top + rect.Height * 0.72f)
            };
            g.FillPolygon(whiteBrush, tail);
        }

        // “译”字
        using var font = new Font("Microsoft YaHei UI", rect.Height * 0.34f, FontStyle.Bold, GraphicsUnit.Pixel);
        using var textBrush = new SolidBrush(global::System.Drawing.Color.FromArgb(255, 115, 92, 242));
        using var sf = new StringFormat { Alignment = StringAlignment.Center, LineAlignment = StringAlignment.Center };
        var textRect = new RectangleF(bubbleRect.Left, bubbleRect.Top + rect.Height * 0.02f, bubbleRect.Width, bubbleRect.Height);
        g.DrawString("译", font, textBrush, textRect, sf);

        return bmp;
    }

    public static Icon CreateTrayIcon(int size = 32)
    {
        using var bmp = RenderBitmap(size);
        var hIcon = bmp.GetHicon();
        try
        {
            using var tmp = Icon.FromHandle(hIcon);
            return (Icon)tmp.Clone();
        }
        finally
        {
            DestroyIcon(hIcon);
        }
    }

    public static ImageSource CreateImageSource(int size = 128)
    {
        using var bmp = RenderBitmap(size);
        using var ms = new MemoryStream();
        bmp.Save(ms, ImageFormat.Png);
        ms.Position = 0;
        var img = new BitmapImage();
        img.BeginInit();
        img.CacheOption = BitmapCacheOption.OnLoad;
        img.StreamSource = ms;
        img.EndInit();
        img.Freeze();
        return img;
    }

    private static GraphicsPath CreateRoundedRect(RectangleF r, float radius)
    {
        var path = new GraphicsPath();
        var d = radius * 2;
        path.AddArc(r.X, r.Y, d, d, 180, 90);
        path.AddArc(r.Right - d, r.Y, d, d, 270, 90);
        path.AddArc(r.Right - d, r.Bottom - d, d, d, 0, 90);
        path.AddArc(r.X, r.Bottom - d, d, d, 90, 90);
        path.CloseFigure();
        return path;
    }

    [global::System.Runtime.InteropServices.DllImport("user32.dll", SetLastError = true)]
    private static extern bool DestroyIcon(IntPtr hIcon);
}
