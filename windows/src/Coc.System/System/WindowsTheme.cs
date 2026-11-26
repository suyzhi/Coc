using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using Coc.Platform.Win32;
using Microsoft.Win32;

namespace Coc.Platform.System;

/// <summary>Windows 浅色/深色系统主题探测与 DWM 原生玻璃/圆角/深色标题栏适配。</summary>
public static class WindowsTheme
{
    private const string PersonalizeKey = @"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize";

    public static bool IsDarkMode
    {
        get
        {
            try
            {
                using var key = Registry.CurrentUser.OpenSubKey(PersonalizeKey, writable: false);
                var val = key?.GetValue("AppsUseLightTheme");
                if (val is int i) return i == 0;
            }
            catch
            {
            }
            return false;
        }
    }

    public static bool IsWindows11OrLater => Environment.OSVersion.Version.Build >= 22000;

    /// <summary>为标准窗口（设置、历史、欢迎）启用原生深色标题栏与 Win11 圆角。</summary>
    public static void ApplyStandardChrome(Window window)
    {
        var hwnd = new WindowInteropHelper(window).Handle;
        if (hwnd == IntPtr.Zero) return;

        var dark = IsDarkMode ? 1 : 0;
        NativeMethods.DwmSetWindowAttribute(hwnd, NativeMethods.DWMWA_USE_IMMERSIVE_DARK_MODE, ref dark, sizeof(int));

        if (IsWindows11OrLater)
        {
            var corner = NativeMethods.DWMWCP_ROUND;
            NativeMethods.DwmSetWindowAttribute(hwnd, NativeMethods.DWMWA_WINDOW_CORNER_PREFERENCE, ref corner, sizeof(int));
        }
    }

    /// <summary>
    /// 尝试启用 Windows 10/11 原生毛玻璃（Acrylic / BlurBehind）；
    /// 注意：对带透明舞台边距的无边框浮窗（AllowsTransparency=True），WPF 自行绘制高质感半透明毛玻璃与阴影以避免边框伪影。
    /// </summary>
    public static void ApplyAcrylicBlur(IntPtr hwnd, bool isDark)
    {
        if (hwnd == IntPtr.Zero) return;
        try
        {
            if (IsWindows11OrLater)
            {
                var backdrop = NativeMethods.DWMSBT_TRANSIENTWINDOW;
                NativeMethods.DwmSetWindowAttribute(hwnd, NativeMethods.DWMWA_SYSTEMBACKDROP_TYPE, ref backdrop, sizeof(int));
                return;
            }

            var accent = new NativeMethods.AccentPolicy
            {
                AccentState = 4, // ACCENT_ENABLE_ACRYLICBLURBEHIND
                AccentFlags = 2,
                GradientColor = isDark ? 0xCC18181Bu : 0xD8FAFAFCu
            };
            var size = Marshal.SizeOf(accent);
            var ptr = Marshal.AllocHGlobal(size);
            try
            {
                Marshal.StructureToPtr(accent, ptr, false);
                var data = new NativeMethods.WindowCompositionAttributeData
                {
                    Attribute = 19, // WCA_ACCENT_POLICY
                    SizeOfData = size,
                    Data = ptr
                };
                NativeMethods.SetWindowCompositionAttribute(hwnd, ref data);
            }
            finally
            {
                Marshal.FreeHGlobal(ptr);
            }
        }
        catch
        {
        }
    }
}
