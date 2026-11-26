using System.Runtime.InteropServices;
using Coc.Platform.Win32;

namespace Coc.Platform.Hotkey;

/// <summary>
/// 通过 Win32 SendInput 模拟 Ctrl+C / Ctrl+V。
/// 触发热键时用户可能仍按住 Alt/Shift/Win，这里先安全释放残留修饰键再发送组合键。
/// </summary>
public static class KeySimulator
{
    private static bool IsKeyDown(ushort vk) => (NativeMethods.GetAsyncKeyState(vk) & 0x8000) != 0;

    private static NativeMethods.INPUT MakeKey(ushort vk, bool keyUp, bool extended = false) => new()
    {
        type = NativeMethods.INPUT_KEYBOARD,
        U = new NativeMethods.InputUnion
        {
            ki = new NativeMethods.KEYBDINPUT
            {
                wVk = vk,
                wScan = 0,
                dwFlags = (keyUp ? NativeMethods.KEYEVENTF_KEYUP : 0) | (extended ? NativeMethods.KEYEVENTF_EXTENDEDKEY : 0),
                time = 0,
                dwExtraInfo = IntPtr.Zero
            }
        }
    };

    private static async Task WaitModifiersReleasedBriefAsync()
    {
        for (var i = 0; i < 8; i++)
        {
            if (!IsKeyDown(NativeMethods.VK_LMENU) &&
                !IsKeyDown(NativeMethods.VK_RMENU) &&
                !IsKeyDown(NativeMethods.VK_LWIN) &&
                !IsKeyDown(NativeMethods.VK_RWIN) &&
                !IsKeyDown(NativeMethods.VK_LSHIFT) &&
                !IsKeyDown(NativeMethods.VK_RSHIFT))
            {
                return;
            }
            await Task.Delay(18).ConfigureAwait(false);
        }
    }

    private static void SendCtrlShortcut(ushort keyVk)
    {
        var inputs = new List<NativeMethods.INPUT>(12);

        // 先按下 Ctrl（若 Alt 仍被按住，先按 Ctrl 再抬 Alt 可防止触发目标窗口菜单栏激活）
        inputs.Add(MakeKey(NativeMethods.VK_LCONTROL, keyUp: false));

        if (IsKeyDown(NativeMethods.VK_LMENU)) inputs.Add(MakeKey(NativeMethods.VK_LMENU, keyUp: true));
        if (IsKeyDown(NativeMethods.VK_RMENU)) inputs.Add(MakeKey(NativeMethods.VK_RMENU, keyUp: true, extended: true));
        if (IsKeyDown(NativeMethods.VK_LSHIFT)) inputs.Add(MakeKey(NativeMethods.VK_LSHIFT, keyUp: true));
        if (IsKeyDown(NativeMethods.VK_RSHIFT)) inputs.Add(MakeKey(NativeMethods.VK_RSHIFT, keyUp: true, extended: true));
        if (IsKeyDown(NativeMethods.VK_LWIN)) inputs.Add(MakeKey(NativeMethods.VK_LWIN, keyUp: true, extended: true));
        if (IsKeyDown(NativeMethods.VK_RWIN)) inputs.Add(MakeKey(NativeMethods.VK_RWIN, keyUp: true, extended: true));

        inputs.Add(MakeKey(keyVk, keyUp: false));
        inputs.Add(MakeKey(keyVk, keyUp: true));
        inputs.Add(MakeKey(NativeMethods.VK_LCONTROL, keyUp: true));

        var arr = inputs.ToArray();
        NativeMethods.SendInput((uint)arr.Length, arr, Marshal.SizeOf<NativeMethods.INPUT>());
    }

    public static async Task CopyAsync()
    {
        await WaitModifiersReleasedBriefAsync().ConfigureAwait(false);
        SendCtrlShortcut(NativeMethods.VK_C);
    }

    public static async Task PasteAsync()
    {
        await WaitModifiersReleasedBriefAsync().ConfigureAwait(false);
        SendCtrlShortcut(NativeMethods.VK_V);
    }
}
