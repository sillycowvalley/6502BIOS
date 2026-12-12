using System.Reflection;

namespace Hopper6502;

/// <summary>The start-up screen, shown on Windows while the main window is being built; also Help → About.</summary>
public partial class SplashView : HostedView
{
    public SplashView()
    {
        InitializeComponent();
        Title = "Hopper 6502 IDE";
        OpenSize = new Avalonia.Size(560, 300);
        Resizable = false;
        Borderless = true;
        VersionText.Text = $"Version {Version}   ·   Starting…";
        PointerPressed += (_, _) =>
        {
            if (IsAbout) RequestClose();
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

    /// <summary>The app's version, without any source revision suffix (the app sets it from its own assembly).</summary>
    public static string Version { get; set; } = VersionOf(typeof(SplashView).Assembly);

    /// <summary>An assembly's informational version, without any source revision suffix.</summary>
    public static string VersionOf(Assembly assembly)
    {
        var info = assembly.GetCustomAttribute<AssemblyInformationalVersionAttribute>()?.InformationalVersion ?? "";
        int plus = info.IndexOf('+');
        return plus >= 0 ? info[..plus] : info;
    }
}
