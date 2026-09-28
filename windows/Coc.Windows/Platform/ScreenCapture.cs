using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;
using System.Text;
using Coc.Core;

namespace Coc.Platform;

/// <summary>
/// 全屏框选截图（对应 macOS 的 screencapture -i）。
/// 用原生 Win32 弹窗 + GDI+ 绘制，坐标全部是物理像素，多显示器/不同缩放都不需要换算。
/// 空格或 W 切换「窗口模式」，Esc / 右键取消。
/// </summary>
public static class ScreenCapture
{
    /// <summary>框选屏幕区域，返回裁剪后的位图；取消返回 null。</summary>
    public static Task<Bitmap?> CaptureRegionAsync()
    {
        var tcs = new TaskCompletionSource<Bitmap?>();
        var thread = new Thread(() =>
        {
            try { tcs.SetResult(RunOverlay()); }
            catch (Exception ex) { Log.Warn("截图失败：" + ex); tcs.SetResult(null); }
        });
        thread.SetApartmentState(ApartmentState.STA);
        thread.IsBackground = true;
        thread.Start();
        return tcs.Task;
    }

    private static Bitmap? RunOverlay()
    {
        int vx = Native.GetSystemMetrics(Native.SM_XVIRTUALSCREEN);
        int vy = Native.GetSystemMetrics(Native.SM_YVIRTUALSCREEN);
        int vw = Native.GetSystemMetrics(Native.SM_CXVIRTUALSCREEN);
        int vh = Native.GetSystemMetrics(Native.SM_CYVIRTUALSCREEN);
        if (vw <= 0 || vh <= 0) return null;

        var full = new Bitmap(vw, vh, PixelFormat.Format32bppArgb);
        using (var g = Graphics.FromImage(full))
        {
            g.CopyFromScreen(vx, vy, 0, 0, new Size(vw, vh), CopyPixelOperation.SourceCopy);
        }

        var state = new OverlayState { Full = full, Bounds = new Rectangle(vx, vy, vw, vh) };

        var className = "CocShotOverlay_" + Guid.NewGuid().ToString("N");
        var wndProc = new WndProcDelegate((h, m, w, l) => OverlayProc(h, m, w, l, state));

        var wc = new WNDCLASSEX
        {
            cbSize = Marshal.SizeOf<WNDCLASSEX>(),
            style = 0,
            lpfnWndProc = Marshal.GetFunctionPointerForDelegate(wndProc),
            hInstance = GetModuleHandle(null),
            hCursor = Native.LoadCursorW(IntPtr.Zero, Native.IDC_CROSS),
            lpszClassName = className,
        };
        var atom = RegisterClassEx(ref wc);
        if (atom == 0)
        {
            Log.Warn("注册截图窗口类失败：" + Marshal.GetLastWin32Error());
            full.Dispose();
            return null;
        }

        var hwnd = CreateWindowEx(
            Native.WS_EX_TOPMOST | 0x00000080 /*WS_EX_TOOLWINDOW*/,
            className, "Coc 截图", unchecked((int)0x80000000) /*WS_POPUP*/,
            vx, vy, vw, vh,
            IntPtr.Zero, IntPtr.Zero, wc.hInstance, IntPtr.Zero);
        if (hwnd == IntPtr.Zero)
        {
            Log.Warn("创建截图窗口失败：" + Marshal.GetLastWin32Error());
            UnregisterClass(className, wc.hInstance);
            full.Dispose();
            return null;
        }

        state.Hwnd = hwnd;
        state.ClassName = className;
        state.HInstance = wc.hInstance;

        ShowWindow(hwnd, 5 /*SW_SHOW*/);
        SetForegroundWindow(hwnd);
        SetFocus(hwnd);
        SetCapture(hwnd);

        while (GetMessage(out var msg, IntPtr.Zero, 0, 0) > 0)
        {
            TranslateMessage(ref msg);
            DispatchMessage(ref msg);
        }

        GC.KeepAlive(wndProc);
        try { UnregisterClass(className, wc.hInstance); } catch { }

        Bitmap? result = null;
        if (state.Result is Rectangle r && r.Width > 0 && r.Height > 0)
        {
            try { result = full.Clone(r, PixelFormat.Format32bppArgb); }
            catch (Exception ex) { Log.Warn("裁剪截图失败：" + ex.Message); }
        }
        full.Dispose();
        return result;
    }

    private sealed class OverlayState
    {
        public Bitmap Full = null!;
        public Rectangle Bounds;
        public IntPtr Hwnd;
        public string ClassName = "";
        public IntPtr HInstance;
        public bool Dragging;
        public Point Start;
        public Point Current;
        public bool WindowMode;
        public Rectangle HoverRect;
        public Rectangle? Result;
    }

    private static IntPtr OverlayProc(IntPtr hwnd, int msg, IntPtr wParam, IntPtr lParam, OverlayState s)
    {
        switch (msg)
        {
            case Native.WM_PAINT:
            {
                var ps = new PAINTSTRUCT();
                var hdc = BeginPaint(hwnd, ref ps);
                using (var g = Graphics.FromHdc(hdc))
                {
                    g.CompositingMode = CompositingMode.SourceCopy;
                    g.DrawImageUnscaled(s.Full, 0, 0);
                    g.CompositingMode = CompositingMode.SourceOver;

                    var sel = CurrentSelection(s);

                    // 整屏压暗，再把选区/高亮窗口显出来
                    using (var dim = new SolidBrush(Color.FromArgb(110, 0, 0, 0)))
                    {
                        var region = new Region(new Rectangle(0, 0, s.Bounds.Width, s.Bounds.Height));
                        if (sel.Width > 0 && sel.Height > 0) region.Exclude(sel);
                        g.FillRegion(dim, region);
                        region.Dispose();
                    }

                    if (sel.Width > 0 && sel.Height > 0)
                    {
                        using var pen = new Pen(Color.FromArgb(230, 60, 150, 255), 2) { Alignment = PenAlignment.Inset };
                        g.DrawRectangle(pen, sel);
                        DrawBadge(g, sel, s);
                    }
                    DrawHint(g, s);
                }
                EndPaint(hwnd, ref ps);
                return IntPtr.Zero;
            }
            case Native.WM_ERASEBKGND:
                return new IntPtr(1);
            case 0x0020: // WM_SETCURSOR
                Native.SetCursor(Native.LoadCursorW(IntPtr.Zero, s.WindowMode ? Native.IDC_HAND : Native.IDC_CROSS));
                return new IntPtr(1);
            case Native.WM_MOUSEMOVE:
            {
                var p = new Point(unchecked((short)(lParam.ToInt32() & 0xFFFF)), unchecked((short)((lParam.ToInt32() >> 16) & 0xFFFF)));
                if (s.Dragging) { s.Current = p; InvalidateRect(hwnd, IntPtr.Zero, false); }
                else if (s.WindowMode)
                {
                    var rect = WindowUnderCursor(CursorScreenPoint(s));
                    if (rect != s.HoverRect)
                    {
                        s.HoverRect = rect;
                        InvalidateRect(hwnd, IntPtr.Zero, false);
                    }
                }
                return IntPtr.Zero;
            }
            case Native.WM_LBUTTONDOWN:
                if (s.WindowMode)
                {
                    var rect = WindowUnderCursor(CursorScreenPoint(s));
                    Finish(s, rect);
                    return IntPtr.Zero;
                }
                s.Dragging = true;
                s.Start = new Point(unchecked((short)(lParam.ToInt32() & 0xFFFF)), unchecked((short)((lParam.ToInt32() >> 16) & 0xFFFF)));
                s.Current = s.Start;
                SetCapture(hwnd);
                InvalidateRect(hwnd, IntPtr.Zero, false);
                return IntPtr.Zero;
            case Native.WM_LBUTTONUP:
                if (s.Dragging)
                {
                    s.Dragging = false;
                    ReleaseCapture();
                    var sel = CurrentSelection(s);
                    // 单击不拖动：当作「取窗口」
                    if (sel.Width < 4 || sel.Height < 4)
                    {
                        sel = WindowUnderCursor(CursorScreenPoint(s));
                    }
                    Finish(s, sel);
                }
                return IntPtr.Zero;
            case Native.WM_RBUTTONDOWN:
                Finish(s, Rectangle.Empty);
                return IntPtr.Zero;
            case Native.WM_KEYDOWN:
            {
                int key = wParam.ToInt32();
                if (key == Native_VK.Escape) { Finish(s, Rectangle.Empty); return IntPtr.Zero; }
                if (key == Native_VK.Space || key == 0x57 /*W*/)
                {
                    s.WindowMode = !s.WindowMode;
                    s.HoverRect = s.WindowMode ? WindowUnderCursor(CursorScreenPoint(s)) : Rectangle.Empty;
                    InvalidateRect(hwnd, IntPtr.Zero, false);
                    return IntPtr.Zero;
                }
                if (key == Native_VK.Return) { Finish(s, CurrentSelection(s)); return IntPtr.Zero; }
                return IntPtr.Zero;
            }
            case 0x0002: // WM_DESTROY
                PostQuitMessage(0);
                return IntPtr.Zero;
        }
        return DefWindowProc(hwnd, msg, wParam, lParam);
    }

    private static Rectangle CurrentSelection(OverlayState s)
    {
        if (s.WindowMode) return s.HoverRect;
        if (!s.Dragging && s.Start == Point.Empty && s.Current == Point.Empty) return Rectangle.Empty;
        var x1 = Math.Min(s.Start.X, s.Current.X);
        var y1 = Math.Min(s.Start.Y, s.Current.Y);
        var x2 = Math.Max(s.Start.X, s.Current.X);
        var y2 = Math.Max(s.Start.Y, s.Current.Y);
        return Rectangle.FromLTRB(x1, y1, x2, y2);
    }

    private static Point CursorScreenPoint(OverlayState s)
    {
        GetCursorPos(out var p);
        return new Point(p.X, p.Y);
    }

    private static void Finish(OverlayState s, Rectangle clientRect)
    {
        if (clientRect.Width > 0 && clientRect.Height > 0)
        {
            var r = clientRect;
            r.Intersect(new Rectangle(0, 0, s.Bounds.Width, s.Bounds.Height));
            s.Result = r;
        }
        ReleaseCapture();
        DestroyWindow(s.Hwnd);
        PostQuitMessage(0);
    }

    private static void DrawBadge(Graphics g, Rectangle sel, OverlayState s)
    {
        var text = s.WindowMode ? "窗口模式" : $"{sel.Width} × {sel.Height}";
        using var font = new Font("Segoe UI", 9.5f);
        var size = g.MeasureString(text, font);
        var x = sel.X;
        var y = sel.Y - size.Height - 8;
        if (y < 4) y = sel.Y + 8;
        using var bg = new SolidBrush(Color.FromArgb(220, 32, 34, 38));
        g.FillRectangle(bg, x, y, size.Width + 14, size.Height + 6);
        using var fg = new SolidBrush(Color.White);
        g.DrawString(text, font, fg, x + 7, y + 3);
    }

    private static void DrawHint(Graphics g, OverlayState s)
    {
        const string hint = "拖动框选区域 · 空格切换窗口模式 · 回车确认 · Esc / 右键取消";
        using var font = new Font("Microsoft YaHei UI", 10.5f);
        var size = g.MeasureString(hint, font);
        var x = (s.Bounds.Width - size.Width) / 2f;
        const float y = 24f;
        using var bg = new SolidBrush(Color.FromArgb(200, 20, 21, 24));
        g.FillRectangle(bg, x - 14, y - 6, size.Width + 28, size.Height + 12);
        using var fg = new SolidBrush(Color.FromArgb(235, 238, 240));
        g.DrawString(hint, font, fg, x, y);
    }

    /// <summary>取鼠标下的顶层窗口矩形（换算成 overlay 客户区坐标）。</summary>
    private static Rectangle WindowUnderCursor(Point screenPoint)
    {
        try
        {
            var hwnd = Native.WindowFromPoint(new POINT(screenPoint.X, screenPoint.Y));
            if (hwnd == IntPtr.Zero) return Rectangle.Empty;
            var root = Native.GetAncestor(hwnd, Native.GA_ROOT);
            if (root == IntPtr.Zero) root = hwnd;
            var desktop = Native.GetDesktopWindow();
            if (root == desktop) return Rectangle.Empty;
            if (!Native.GetWindowRect(root, out var rect)) return Rectangle.Empty;
            if (rect.Width < 8 || rect.Height < 8) return Rectangle.Empty;

            var vx = Native.GetSystemMetrics(Native.SM_XVIRTUALSCREEN);
            var vy = Native.GetSystemMetrics(Native.SM_YVIRTUALSCREEN);
            var client = new Rectangle(rect.Left - vx, rect.Top - vy, rect.Width, rect.Height);
            client.Intersect(new Rectangle(0, 0,
                Native.GetSystemMetrics(Native.SM_CXVIRTUALSCREEN),
                Native.GetSystemMetrics(Native.SM_CYVIRTUALSCREEN)));
            return client;
        }
        catch { return Rectangle.Empty; }
    }

    /// <summary>裁掉四周纯色留白（截图 OCR 时很有用）。</summary>
    public static Bitmap TrimUniformBorder(Bitmap src, int tolerance = 6)
    {
        try
        {
            int w = src.Width, h = src.Height;
            if (w < 8 || h < 8) return src;
            var data = src.LockBits(new Rectangle(0, 0, w, h), ImageLockMode.ReadOnly, PixelFormat.Format32bppArgb);
            var stride = Math.Abs(data.Stride);
            var buffer = new byte[stride * h];
            Marshal.Copy(data.Scan0, buffer, 0, buffer.Length);
            src.UnlockBits(data);

            Color At(int x, int y)
            {
                var i = y * stride + x * 4;
                return Color.FromArgb(buffer[i + 3], buffer[i + 2], buffer[i + 1], buffer[i]);
            }

            var corner = At(0, 0);
            bool Similar(Color c) =>
                Math.Abs(c.R - corner.R) <= tolerance && Math.Abs(c.G - corner.G) <= tolerance &&
                Math.Abs(c.B - corner.B) <= tolerance && Math.Abs(c.A - corner.A) <= tolerance;

            int top = 0, bottom = h - 1, left = 0, right = w - 1;
            while (top < bottom && RowUniform(top)) top++;
            while (bottom > top && RowUniform(bottom)) bottom--;
            while (left < right && ColUniform(left)) left++;
            while (right > left && ColUniform(right)) right--;

            bool RowUniform(int y)
            {
                for (var x = 0; x < w; x += Math.Max(1, w / 64)) if (!Similar(At(x, y))) return false;
                return true;
            }
            bool ColUniform(int x)
            {
                for (var y = 0; y < h; y += Math.Max(1, h / 64)) if (!Similar(At(x, y))) return false;
                return true;
            }

            var rect = Rectangle.FromLTRB(left, top, right + 1, bottom + 1);
            if (rect.Width < 4 || rect.Height < 4) return src;
            if (rect.Width == w && rect.Height == h) return src;
            var cropped = src.Clone(rect, PixelFormat.Format32bppArgb);
            return cropped;
        }
        catch { return src; }
    }

    // ---- Win32 声明 ----

    private delegate IntPtr WndProcDelegate(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    private struct WNDCLASSEX
    {
        public int cbSize;
        public uint style;
        public IntPtr lpfnWndProc;
        public int cbClsExtra;
        public int cbWndExtra;
        public IntPtr hInstance;
        public IntPtr hIcon;
        public IntPtr hCursor;
        public IntPtr hbrBackground;
        [MarshalAs(UnmanagedType.LPWStr)] public string? lpszMenuName;
        [MarshalAs(UnmanagedType.LPWStr)] public string lpszClassName;
        public IntPtr hIconSm;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct PAINTSTRUCT
    {
        public IntPtr hdc;
        public bool fErase;
        public RECT rcPaint;
        public bool fRestore;
        public bool fIncUpdate;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 32)] public byte[] rgbReserved;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct MSG
    {
        public IntPtr hwnd;
        public uint message;
        public IntPtr wParam;
        public IntPtr lParam;
        public uint time;
        public POINT pt;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern ushort RegisterClassEx(ref WNDCLASSEX lpwcx);

    [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    private static extern IntPtr CreateWindowEx(int dwExStyle, string lpClassName, string lpWindowName,
        int dwStyle, int x, int y, int nWidth, int nHeight, IntPtr hWndParent, IntPtr hMenu, IntPtr hInstance, IntPtr lpParam);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    private static extern bool UnregisterClass(string lpClassName, IntPtr hInstance);

    [DllImport("user32.dll")] private static extern bool DestroyWindow(IntPtr hWnd);
    [DllImport("user32.dll")] private static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] private static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] private static extern IntPtr SetFocus(IntPtr hWnd);
    [DllImport("user32.dll")] private static extern IntPtr SetCapture(IntPtr hWnd);
    [DllImport("user32.dll")] private static extern bool ReleaseCapture();
    [DllImport("user32.dll")] private static extern bool GetCursorPos(out POINT lpPoint);
    [DllImport("user32.dll")] private static extern IntPtr BeginPaint(IntPtr hWnd, ref PAINTSTRUCT lpPaint);
    [DllImport("user32.dll")] private static extern bool EndPaint(IntPtr hWnd, ref PAINTSTRUCT lpPaint);
    [DllImport("user32.dll")] private static extern bool InvalidateRect(IntPtr hWnd, IntPtr lpRect, bool bErase);
    [DllImport("user32.dll")] private static extern IntPtr DefWindowProc(IntPtr hWnd, int msg, IntPtr wParam, IntPtr lParam);
    [DllImport("user32.dll")] private static extern int GetMessage(out MSG lpMsg, IntPtr hWnd, uint wMsgFilterMin, uint wMsgFilterMax);
    [DllImport("user32.dll")] private static extern bool TranslateMessage(ref MSG lpMsg);
    [DllImport("user32.dll")] private static extern IntPtr DispatchMessage(ref MSG lpmsg);
    [DllImport("user32.dll")] private static extern void PostQuitMessage(int nExitCode);
    [DllImport("kernel32.dll", CharSet = CharSet.Unicode)] private static extern IntPtr GetModuleHandle(string? lpModuleName);
}
