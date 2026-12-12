using System.Runtime.Versioning;
using Avalonia;
using Avalonia.Browser;
using Avalonia.Media.Fonts;

[assembly: SupportedOSPlatform("browser")]

namespace Hopper6502;

internal static class Program
{
    private static async Task Main(string[] args)
    {
        Host.Platform = new BrowserPlatform();
        SplashView.Version = SplashView.VersionOf(typeof(Program).Assembly);
        await AppBuilder.Configure<App>()
            .WithInterFont()
            .ConfigureFonts(fonts => fonts.AddFontCollection(new EmbeddedFontCollection(new Uri("fonts:Hopper"), new Uri("avares://Hopper6502.Browser/Assets/Fonts"))))
            .StartBrowserAppAsync("out");
    }
}
