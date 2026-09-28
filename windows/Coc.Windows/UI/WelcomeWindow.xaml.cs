using System.Windows;
using System.Windows.Media.Imaging;
using Coc.Core;
using Coc.Platform;

namespace Coc.UI;

public partial class WelcomeWindow : Window
{
    public static WelcomeWindow Shared { get; } = new();

    private WelcomeWindow()
    {
        InitializeComponent();
        try
        {
            var stream = Application.GetResourceStream(new Uri("pack://application:,,,/Resources/Coc.ico"))?.Stream;
            if (stream is not null)
            {
                var decoder = BitmapDecoder.Create(stream, BitmapCreateOptions.None, BitmapCacheOption.OnLoad);
                AppIcon.Source = decoder.Frames.OrderByDescending(f => f.PixelWidth).First();
            }
        }
        catch (Exception ex) { Log.Warn("加载图标失败：" + ex.Message); }

        OcrHint.Text = "当前系统可用的 OCR 语言：" + OcrService.AvailableLanguages();
        Closed += (_, _) => MarkOnboarded();
    }

    public void ShowAndActivate()
    {
        if (!IsVisible) Show();
        Activate();
    }

    private void MarkOnboarded()
    {
        AppSettings.Shared.Data.Onboarded = true;
        AppSettings.Shared.SaveNow();
    }

    private void Settings_Click(object sender, RoutedEventArgs e)
    {
        SettingsWindow.Shared.ShowAndActivate("services");
    }

    private void Done_Click(object sender, RoutedEventArgs e)
    {
        MarkOnboarded();
        Close();
        Toast.Show("选中任意文本，按 Alt+D 试试", "sparkles");
    }
}
