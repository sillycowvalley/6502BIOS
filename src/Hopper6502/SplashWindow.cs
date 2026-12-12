using Avalonia.Controls;

namespace Hopper6502;

/// <summary>The start-up screen on Windows: the splash view in a window without a frame.</summary>
public sealed class SplashWindow : Window
{
    public SplashWindow()
    {
        Title = "Hopper 6502 IDE";
        Width = 560;
        Height = 300;
        CanResize = false;
        SystemDecorations = SystemDecorations.None;
        WindowStartupLocation = WindowStartupLocation.CenterScreen;
        Content = new SplashView();
    }
}
