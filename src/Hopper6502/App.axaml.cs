using System.Diagnostics;
using Avalonia;
using Avalonia.Controls;
using Avalonia.Controls.ApplicationLifetimes;
using Avalonia.Markup.Xaml;
using Avalonia.Styling;
using Avalonia.Threading;

namespace Hopper6502;

public partial class App : Application
{
    /// <summary>The shortest time the splash screen stays up, so it does not flash.</summary>
    private static readonly TimeSpan SplashTime = TimeSpan.FromMilliseconds(1200);

    public override void Initialize()
    {
        if (!Host.HasPlatform) Host.Platform = new DesktopPlatform();
        SplashView.Version = SplashView.VersionOf(typeof(App).Assembly);
        AvaloniaXamlLoader.Load(this);
    }

    public override void OnFrameworkInitializationCompleted()
    {
        RequestedThemeVariant = SavedSettings.Current.DarkMode ? ThemeVariant.Dark : ThemeVariant.Light;
        if (ApplicationLifetime is IClassicDesktopStyleApplicationLifetime desktop)
        {
            // An error the IDE did not expect: kept in crash.log and shown in Messages, and the
            // IDE carries on rather than closing with the work in it.
            Dispatcher.UIThread.UnhandledException += (_, e) =>
            {
                string log = Path.Combine(AppSettings.Folder, "crash.log");
                try
                {
                    Directory.CreateDirectory(AppSettings.Folder);
                    File.AppendAllText(log, $"{DateTime.Now:yyyy-MM-dd HH:mm:ss}\n{e.Exception}\n\n");
                }
                catch (Exception ex) when (ex is IOException or UnauthorizedAccessException)
                {
                }
                (desktop.MainWindow as MainWindow)?.View.Report(
                    $"The IDE hit an error and carried on: {e.Exception.GetType().Name}: {e.Exception.Message} (the details are in {log}; Tools → Open Settings Folder).",
                    MessageLevel.Error);
                e.Handled = true;
            };
            // The splash is the main window until the real one is ready. Closing it must not
            // end the app, so shutdown is explicit until the swap is done.
            desktop.ShutdownMode = ShutdownMode.OnExplicitShutdown;
            var splash = new SplashWindow();
            WindowLayout.CentreOn(splash, SavedSettings.Current.MainWindow);
            desktop.MainWindow = splash;
            splash.Opened += async (_, _) =>
            {
                var shown = Stopwatch.StartNew();
                // Let the splash paint before the slow part starts.
                await Dispatcher.UIThread.InvokeAsync(() => { }, DispatcherPriority.Background);
                await Task.Delay(50);

                string[] files = desktop.Args ?? Array.Empty<string>();
                var main = new MainWindow(files);

                var left = SplashTime - shown.Elapsed;
                if (left > TimeSpan.Zero) await Task.Delay(left);

                desktop.MainWindow = main;
                main.Show();
                splash.Close();
                desktop.ShutdownMode = ShutdownMode.OnMainWindowClose;
            };
        }
        base.OnFrameworkInitializationCompleted();
    }
}
