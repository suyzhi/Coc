using System.Globalization;
using System.Windows;
using System.Windows.Data;
using System.Windows.Media;
using Coc.Core;

namespace Coc.UI;

public sealed class BoolToVisibilityConverter : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture)
    {
        var flag = value is true;
        if (parameter is string s && s.Equals("invert", StringComparison.OrdinalIgnoreCase)) flag = !flag;
        return flag ? Visibility.Visible : Visibility.Collapsed;
    }

    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture)
        => value is Visibility.Visible;
}

public sealed class NullToVisibilityConverter : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture)
    {
        var has = value is not null && (value is not string s || s.Length > 0);
        if (parameter is string p && p.Equals("invert", StringComparison.OrdinalIgnoreCase)) has = !has;
        return has ? Visibility.Visible : Visibility.Collapsed;
    }

    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => Binding.DoNothing;
}

public sealed class ServiceIconConverter : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture)
    {
        var type = value is ServiceType t ? t : ServiceType.Google;
        return Icons.Geometry(type.Icon());
    }

    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => Binding.DoNothing;
}

public sealed class ServiceColorConverter : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture)
    {
        var type = value is ServiceType t ? t : ServiceType.Google;
        return type switch
        {
            ServiceType.Google => new SolidColorBrush(Color.FromRgb(0x42, 0x85, 0xF4)),
            ServiceType.Microsoft => new SolidColorBrush(Color.FromRgb(0x00, 0x78, 0xD4)),
            ServiceType.DeepL => new SolidColorBrush(Color.FromRgb(0x0F, 0x2B, 0x46)),
            ServiceType.OpenAi => new SolidColorBrush(Color.FromRgb(0x10, 0xA3, 0x7F)),
            ServiceType.Claude => new SolidColorBrush(Color.FromRgb(0xD9, 0x77, 0x57)),
            _ => new SolidColorBrush(Color.FromRgb(0x6B, 0x70, 0x75)),
        };
    }

    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => Binding.DoNothing;
}

public sealed class LanguageListConverter : IValueConverter
{
    public object Convert(object value, Type targetType, object parameter, CultureInfo culture) => Lang.Concrete;

    public object ConvertBack(object value, Type targetType, object parameter, CultureInfo culture) => Binding.DoNothing;
}
