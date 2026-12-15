using System.Runtime.Versioning;
using Avalonia;
using Avalonia.Browser;
using Avalonia.Media.Fonts;

[assembly: SupportedOSPlatform("browser")]

namespace Hopper6502;

internal static class Program
{
    /// <summary>The visitor's drive, read from IndexedDB before the page draws.</summary>
    public static BoardDrive? Drive { get; private set; }

    private static async Task Main(string[] args)
    {
        Drive = await BoardDrive.OpenAsync();
        await PageDownload.LoadAsync();
        await WebSerialLink.LoadAsync();
        await AppBuilder.Configure<App>()
            .WithInterFont()
            .ConfigureFonts(fonts => fonts.AddFontCollection(new EmbeddedFontCollection(new Uri("fonts:Hopper"), new Uri("avares://Hopper6502.Board.Browser/Assets/Fonts"))))
            .StartBrowserAppAsync("out");
    }
}
