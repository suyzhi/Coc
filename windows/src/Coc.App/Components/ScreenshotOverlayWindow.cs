using System.Drawing;
using System.IO;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using System.Windows.Shapes;
using Coc.Platform.Capture;
using Coc.Platform.Win32;
using Brushes = System.Windows.Media.Brushes;
using Color = System.Windows.Media.Color;
using Cursors = System.Windows.Input.Cursors;
using KeyEventArgs = System.Windows.Input.KeyEventArgs;
using MouseEventArgs = System.Windows.Input.MouseEventArgs;
using Point = System.Windows.Point;
using Rectangle = System.Drawing.Rectangle;

namespace Coc.App.Components;

/// <summary>
/// 全虚拟桌面（多显示器）冻结框选截图遮罩层：
/// - 拖动框选任意区域，实时显示像素尺寸徽标
/// - 按空格键切换「窗口吸附模式」（自动高亮光标下的顶级窗口）
/// - 按 Esc 或右键取消
/// </summary>
public sealed class ScreenshotOverlayWindow : Window
{
    private readonly CapturedScreen _captured;
    private readonly Canvas _canvas;
    private readonly System.Windows.Shapes.Path _dimOverlay;
    private readonly Border _selectionBorder;
    private readonly Border _sizeBadge;
    private readonly TextBlock _sizeText;
    private readonly TextBlock _hintText;

    private bool _isDragging;
    private bool _windowSnapMode;
    private Point _dragStartDip;
    private Rect _currentSelectionDip = Rect.Empty;
    private Rectangle? _snappedPhysicalRect;
    private double _dpiX = 1.0;
    private double _dpiY = 1.0;
    private IntPtr _hwnd;

    public Bitmap? ResultBitmap { get; private set; }

    private ScreenshotOverlayWindow(CapturedScreen captured)
    {
        _captured = captured;

        WindowStyle = WindowStyle.None;
        ResizeMode = ResizeMode.NoResize;
        Topmost = true;
        ShowInTaskbar = false;
        AllowsTransparency = false;
        Cursor = Cursors.Cross;
        Background = Brushes.Black;

        var bgImage = new System.Windows.Controls.Image
        {
            Source = ToBitmapSource(captured.Bitmap),
            Stretch = Stretch.Fill
        };

        _dimOverlay = new System.Windows.Shapes.Path
        {
            Fill = new SolidColorBrush(Color.FromArgb(0x78, 0x00, 0x00, 0x00)),
            IsHitTestVisible = false
        };

        _selectionBorder = new Border
        {
            BorderBrush = new SolidColorBrush(Color.FromRgb(0x5C, 0x6B, 0xFA)),
            BorderThickness = new Thickness(2),
            Visibility = Visibility.Collapsed,
            IsHitTestVisible = false
        };

        _sizeText = new TextBlock
        {
            Foreground = Brushes.White,
            FontSize = 11.5,
            FontWeight = FontWeights.SemiBold,
            FontFamily = new System.Windows.Media.FontFamily("Cascadia Mono, Consolas, Segoe UI")
        };
        _sizeBadge = new Border
        {
            Background = new SolidColorBrush(Color.FromArgb(0xCC, 0x16, 0x17, 0x1E)),
            CornerRadius = new CornerRadius(6),
            Padding = new Thickness(7, 3, 7, 3),
            Child = _sizeText,
            Visibility = Visibility.Collapsed,
            IsHitTestVisible = false
        };

        _hintText = new TextBlock
        {
            Text = "拖动框选识别区域 · 空格切换窗口模式 · Esc / 右键取消",
            Foreground = Brushes.White,
            FontSize = 12.5,
            FontWeight = FontWeights.Medium
        };
        var hintPill = new Border
        {
            Background = new SolidColorBrush(Color.FromArgb(0xCC, 0x16, 0x17, 0x1E)),
            CornerRadius = new CornerRadius(14),
            Padding = new Thickness(14, 7, 14, 7),
            BorderBrush = new SolidColorBrush(Color.FromArgb(0x40, 0xFF, 0xFF, 0xFF)),
            BorderThickness = new Thickness(1),
            Child = _hintText,
            HorizontalAlignment = System.Windows.HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Top,
            Margin = new Thickness(0, 26, 0, 0),
            IsHitTestVisible = false
        };

        _canvas = new Canvas();
        _canvas.Children.Add(_dimOverlay);
        _canvas.Children.Add(_selectionBorder);
        _canvas.Children.Add(_sizeBadge);

        var root = new Grid();
        root.Children.Add(bgImage);
        root.Children.Add(_canvas);
        root.Children.Add(hintPill);
        Content = root;

        SourceInitialized += OnSourceInitialized;
        Loaded += OnLoaded;
        KeyDown += OnKeyDown;
        MouseLeftButtonDown += OnMouseDown;
        MouseMove += OnMouseMove;
        MouseLeftButtonUp += OnMouseUp;
        MouseRightButtonUp += (_, _) => Cancel();
    }

    public static Task<Bitmap?> CaptureRegionAsync()
    {
        var tcs = new TaskCompletionSource<Bitmap?>();
        var captured = ScreenCapture.CaptureVirtualScreen();
        var overlay = new ScreenshotOverlayWindow(captured);
        overlay.Closed += (_, _) =>
        {
            var result = overlay.ResultBitmap;
            captured.Dispose();
            tcs.TrySetResult(result);
        };
        overlay.Show();
        overlay.Activate();
        return tcs.Task;
    }

    private void OnSourceInitialized(object? sender, EventArgs e)
    {
        _hwnd = new WindowInteropHelper(this).Handle;
        var source = PresentationSource.FromVisual(this);
        _dpiX = source?.CompositionTarget?.TransformToDevice.M11 ?? 1.0;
        _dpiY = source?.CompositionTarget?.TransformToDevice.M22 ?? 1.0;

        Left = _captured.VirtualBounds.Left / _dpiX;
        Top = _captured.VirtualBounds.Top / _dpiY;
        Width = _captured.VirtualBounds.Width / _dpiX;
        Height = _captured.VirtualBounds.Height / _dpiY;
    }

    private void OnLoaded(object sender, RoutedEventArgs e)
    {
        UpdateOverlayGeometry(Rect.Empty);
        Focus();
    }

    private void OnKeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Escape)
        {
            Cancel();
            e.Handled = true;
        }
        else if (e.Key == Key.Space && !_isDragging)
        {
            _windowSnapMode = !_windowSnapMode;
            _hintText.Text = _windowSnapMode
                ? "窗口模式：点击高亮窗口即可识别 · 空格切回框选 · Esc 取消"
                : "拖动框选识别区域 · 空格切换窗口模式 · Esc / 右键取消";
            Cursor = _windowSnapMode ? Cursors.Hand : Cursors.Cross;
            if (!_windowSnapMode)
            {
                _snappedPhysicalRect = null;
                UpdateOverlayGeometry(Rect.Empty);
            }
            else
            {
                UpdateWindowSnapHighlight();
            }
            e.Handled = true;
        }
    }

    private void OnMouseDown(object sender, MouseButtonEventArgs e)
    {
        if (_windowSnapMode)
        {
            if (_snappedPhysicalRect is Rectangle r && r.Width > 6 && r.Height > 6)
            {
                FinishWithPhysicalRect(r);
            }
            return;
        }

        _isDragging = true;
        _dragStartDip = e.GetPosition(_canvas);
        _currentSelectionDip = new Rect(_dragStartDip, new System.Windows.Size(0, 0));
        CaptureMouse();
    }

    private void OnMouseMove(object sender, MouseEventArgs e)
    {
        if (_windowSnapMode)
        {
            UpdateWindowSnapHighlight();
            return;
        }

        if (!_isDragging) return;
        var cur = e.GetPosition(_canvas);
        var x = Math.Min(_dragStartDip.X, cur.X);
        var y = Math.Min(_dragStartDip.Y, cur.Y);
        var w = Math.Abs(cur.X - _dragStartDip.X);
        var h = Math.Abs(cur.Y - _dragStartDip.Y);
        _currentSelectionDip = new Rect(x, y, w, h);
        UpdateOverlayGeometry(_currentSelectionDip);
    }

    private void OnMouseUp(object sender, MouseButtonEventArgs e)
    {
        if (!_isDragging) return;
        _isDragging = false;
        ReleaseMouseCapture();

        var physRect = new Rectangle(
            _captured.VirtualBounds.Left + (int)Math.Round(_currentSelectionDip.X * _dpiX),
            _captured.VirtualBounds.Top + (int)Math.Round(_currentSelectionDip.Y * _dpiY),
            (int)Math.Round(_currentSelectionDip.Width * _dpiX),
            (int)Math.Round(_currentSelectionDip.Height * _dpiY));

        if (physRect.Width < 6 || physRect.Height < 6)
        {
            Cancel();
            return;
        }
        FinishWithPhysicalRect(physRect);
    }

    private void UpdateWindowSnapHighlight()
    {
        NativeMethods.GetCursorPos(out var pt);
        // 临时跳过遮罩自身，通过隐藏窗口命中下层窗口容易闪烁，改用 EnumWindows / 下层矩形
        // 这里临时将遮罩透明度隐藏探测不必要，直接遍历非自身顶级窗口更无闪烁：
        var rect = FindWindowRectUnderPoint(pt.X, pt.Y, _hwnd);
        _snappedPhysicalRect = rect;
        if (rect is Rectangle r)
        {
            var dipRect = new Rect(
                (r.Left - _captured.VirtualBounds.Left) / _dpiX,
                (r.Top - _captured.VirtualBounds.Top) / _dpiY,
                r.Width / _dpiX,
                r.Height / _dpiY);
            UpdateOverlayGeometry(dipRect);
        }
        else
        {
            UpdateOverlayGeometry(Rect.Empty);
        }
    }

    private static Rectangle? FindWindowRectUnderPoint(int x, int y, IntPtr ignoreHwnd)
    {
        Rectangle? found = null;
        EnumWindows((hwnd, _) =>
        {
            if (hwnd == ignoreHwnd || !NativeMethods.IsWindowVisible(hwnd)) return true;
            if (NativeMethods.DwmGetWindowAttribute(
                    hwnd,
                    NativeMethods.DWMWA_EXTENDED_FRAME_BOUNDS,
                    out var r,
                    global::System.Runtime.InteropServices.Marshal.SizeOf<NativeMethods.RECT>()) != 0)
            {
                if (!NativeMethods.GetWindowRect(hwnd, out r)) return true;
            }
            if (r.Width > 30 && r.Height > 30 && x >= r.Left && x <= r.Right && y >= r.Top && y <= r.Bottom)
            {
                found = Rectangle.FromLTRB(r.Left, r.Top, r.Right, r.Bottom);
                return false;
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    private delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [global::System.Runtime.InteropServices.DllImport("user32.dll")]
    private static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

    private void UpdateOverlayGeometry(Rect selectionDip)
    {
        var full = new RectangleGeometry(new Rect(0, 0, Width, Height));
        if (selectionDip.IsEmpty || selectionDip.Width < 2 || selectionDip.Height < 2)
        {
            _dimOverlay.Data = full;
            _selectionBorder.Visibility = Visibility.Collapsed;
            _sizeBadge.Visibility = Visibility.Collapsed;
            return;
        }

        var hole = new RectangleGeometry(selectionDip);
        _dimOverlay.Data = new CombinedGeometry(GeometryCombineMode.Exclude, full, hole);

        Canvas.SetLeft(_selectionBorder, selectionDip.X);
        Canvas.SetTop(_selectionBorder, selectionDip.Y);
        _selectionBorder.Width = selectionDip.Width;
        _selectionBorder.Height = selectionDip.Height;
        _selectionBorder.Visibility = Visibility.Visible;

        var pw = (int)Math.Round(selectionDip.Width * _dpiX);
        var ph = (int)Math.Round(selectionDip.Height * _dpiY);
        _sizeText.Text = $"{pw} × {ph}";
        Canvas.SetLeft(_sizeBadge, Math.Max(6, selectionDip.X));
        Canvas.SetTop(_sizeBadge, selectionDip.Y > 30 ? selectionDip.Y - 26 : selectionDip.Bottom + 6);
        _sizeBadge.Visibility = Visibility.Visible;
    }

    private void FinishWithPhysicalRect(Rectangle rect)
    {
        try
        {
            ResultBitmap = _captured.Crop(rect);
        }
        catch
        {
            ResultBitmap = null;
        }
        Close();
    }

    private void Cancel()
    {
        ResultBitmap = null;
        Close();
    }

    private static BitmapSource ToBitmapSource(Bitmap bmp)
    {
        using var ms = new MemoryStream();
        bmp.Save(ms, global::System.Drawing.Imaging.ImageFormat.Bmp);
        ms.Position = 0;
        var bi = new BitmapImage();
        bi.BeginInit();
        bi.CacheOption = BitmapCacheOption.OnLoad;
        bi.StreamSource = ms;
        bi.EndInit();
        bi.Freeze();
        return bi;
    }
}
