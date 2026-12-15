using Avalonia;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Markup.Xaml;
using Avalonia.Styling;

namespace Hopper6502;

/// <summary>The IDE in the browser: the main view fills the page, with the other windows as panels over it.</summary>
public partial class App : Application
{
    public override void Initialize() => AvaloniaXamlLoader.Load(this);

    public override void OnFrameworkInitializationCompleted()
    {
        var platform = (BrowserPlatform)Host.Platform;
        var settings = SavedSettings.Current;
        if (platform.FirstVisit)
        {
            // The first visit opens the BIOS and a benchmark applet: Ctrl+F5 builds and boots the
            // BIOS, fills the card's /bin and runs the applet.
            settings.OpenFiles = new List<string> { "/BIOS/BIOS.asm", "/Benchmarks/Sieve.asm" };
            settings.ActiveFile = "/Benchmarks/Sieve.asm";
        }
        RequestedThemeVariant = settings.DarkMode ? ThemeVariant.Dark : ThemeVariant.Light;
        if (ApplicationLifetime is ISingleViewApplicationLifetime single)
        {
            var view = new MainView();
            BrowserPage.View = view;
            _ = ConsoleMarker.FollowAsync(view.Terminal);
            BrowserPage.SetTitle(view.Title);
            view.TitleChanged += BrowserPage.SetTitle;
            var shell = new BrowserShell(view);
            platform.Overlays.Attach(shell);
            platform.KeepSettingsSaved(view);
            platform.Store.ImageProblem += text => view.Report(text, MessageLevel.Warning);
            if (platform.FirstVisit)
                view.Report("Welcome. This is the IDE in your browser: the BIOS, Interface, Applets, Benchmarks and Docs folders are built in (read only); " +
                    "your own files go in /Projects and stay in this browser. Ctrl+F5 builds and boots the BIOS and runs Sieve; then click in the Console and type ls /bin.");
            single.MainView = shell;
        }
        base.OnFrameworkInitializationCompleted();
    }
}
