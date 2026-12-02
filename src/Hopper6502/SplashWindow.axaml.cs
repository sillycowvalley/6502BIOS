using System.Reflection;
using Avalonia.Controls;

namespace Hopper6502;

/// <summary>The start-up screen, shown while the main window is being built; also Help → About.</summary>
public partial class SplashWindow : Window
{
    public SplashWindow()
    {
        InitializeComponent();
        VersionText.Text = $"Version {Version}   ·   Starting…";
        PointerPressed += (_, _) =>
        {
            if (IsAbout) Close();
        };
    }

    /// <summary>Shown from Help, About: says so, and closes on a click.</summary>
    public bool IsAbout
    {
        get => isAbout;
        init
        {
            isAbout = value;
            if (value) VersionText.Text = $"Version {Version}   ·   MIT licence   ·   Click to close";
        }
    }

    private readonly bool isAbout;

    /// <summary>The app's version, without any source revision suffix.</summary>
    public static string Version
    {
        get
        {
            var info = typeof(SplashWindow).Assembly
                .GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "";
            int plus = info.IndexOf('+');
            return plus >= 0 ? info[..plus] : info;
        }
    }
}
