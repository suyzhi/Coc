using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Windows.Forms;
using Coc.Platform.Win32;

namespace Coc.Platform.Capture;

public sealed class CapturedScreen : IDisposable
{
    public Bitmap Bitmap { get; }
    public Rectangle VirtualBounds { get; }

    public CapturedScreen(Bitmap bitmap, Rectangle virtualBounds)
    {
        Bitmap = bitmap;
        VirtualBounds = virtualBounds;
    }

    public Bitmap Crop(Rectangle physicalSelectionRect)
    {
        var local = new Rectangle(
            physicalSelectionRect.X - VirtualBounds.X,
            physicalSelectionRect.Y - VirtualBounds.Y,
            physicalSelectionRect.Width,
            physicalSelectionRect.Height);

        local.Intersect(new Rectangle(0, 0, Bitmap.Width, Bitmap.Height));
        if (local.Width <= 0 || local.Height <= 0)
            throw new ArgumentException("截图区域为空");

        return Bitmap.Clone(local, PixelFormat.Format32bppPArgb);
    }

    public void Dispose() => Bitmap.Dispose();
}

/// <summary>多显示器 DPI 感知虚拟桌面截屏与窗口吸附边界探测。</summary>
public static class ScreenCapture
{
    public static CapturedScreen CaptureVirtualScreen()
    {
        var bounds = SystemInformation.VirtualScreen;
        var bmp = new Bitmap(bounds.Width, bounds.Height, PixelFormat.Format32bppPArgb);
        using (var g = Graphics.FromImage(bmp))
        {
            g.CopyFromScreen(bounds.Left, bounds.Top, 0, 0, bounds.Size, CopyPixelOperation.SourceCopy);
        }
        return new CapturedScreen(bmp, bounds);
    }

    /// <summary>查找指定物理坐标下的顶级可见窗口边界（用于截图时按空格切换到窗口框选模式）。</summary>
    public static Rectangle? GetTopLevelWindowBoundsAt(Point physicalPoint, IntPtr ignoreHwnd)
    {
        var hwnd = NativeMethods.WindowFromPoint(new NativeMethods.POINT { X = physicalPoint.X, Y = physicalPoint.Y });
        if (hwnd == IntPtr.Zero) return null;

        var root = NativeMethods.GetAncestor(hwnd, NativeMethods.GA_ROOT);
        if (root == IntPtr.Zero) root = hwnd;
        if (root == ignoreHwnd || !NativeMethods.IsWindowVisible(root)) return null;

        if (NativeMethods.DwmGetWindowAttribute(
                root,
                NativeMethods.DWMWA_EXTENDED_FRAME_BOUNDS,
                out var dwmRect,
                Marshal.SizeOf<NativeMethods.RECT>()) == 0 &&
            dwmRect.Width > 10 && dwmRect.Height > 10)
        {
            return Rectangle.FromLTRB(dwmRect.Left, dwmRect.Top, dwmRect.Right, dwmRect.Bottom);
        }

        if (NativeMethods.GetWindowRect(root, out var rect) && rect.Width > 10 && rect.Height > 10)
        {
            return Rectangle.FromLTRB(rect.Left, rect.Top, rect.Right, rect.Bottom);
        }
        return null;
    }
}
