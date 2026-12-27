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
        // The board's card and flash from IndexedDB first: the IDE's file store holds them from the start.
        Host.Platform = new BrowserPlatform(await ImageStore.LoadAllAsync());
        BuiltPrograms.Load(BrowserFileStore.Resource("release/programs.bin"), "/");
        await WebSerialLink.LoadAsync();
        await WebSoundOutput.LoadAsync();
        await PageKeys.WatchAsync(BrowserKeys.IdePasses);
        SplashView.Version = SplashView.VersionOf(typeof(Program).Assembly);
        await AppBuilder.Configure<App>()
            .WithInterFont()
            .ConfigureFonts(fonts => fonts.AddFontCollection(new EmbeddedFontCollection(new Uri("fonts:Hopper"), new Uri("avares://Hopper6502.Browser/Assets/Fonts"))))
            .StartBrowserAppAsync("out");
    }
}
