using Avalonia.Controls;
using Avalonia.Headless.XUnit;
using Avalonia.LogicalTree;

namespace Hopper6502.IdeTests;

/// <summary>
/// View → Hopper Mode: Hopper's menus apart from Hopper Assembly's, each mode's open files kept
/// apart, and each mode building only its own programs.
/// </summary>
public class HopperModeTests
{
    private static MainView Open(bool hopperMode, params string[] files)
    {
        SavedSettings.Detached = true;
        SavedSettings.Current = new AppSettings
        {
            HopperMode = hopperMode,
            Board = Hopper6502.Emu.BoardModel.V2,
            CardPath = Path.Combine(TestPaths.TempFolder(), "CF.img"),
            FlashPath = Path.Combine(TestPaths.TempFolder(), "Flash.bin"),
        };
        var host = new MainWindow(files);
        host.Show();
        var window = host.View;
        HopperWindowTests.Pump(window, () => true);
        return window;
    }

    /// <summary>The menu item with this header (its access key's underscore left out), wherever it is in the menu bar.</summary>
    private static MenuItem Item(MainView window, string header) =>
        window.GetLogicalDescendants().OfType<MenuItem>().First(m => (m.Header as string)?.Replace("_", "") == header);

    [AvaloniaFact]
    public void HoppersMenusAreApartFromHopperAssemblys()
    {
        var window = Open(hopperMode: true);
        Assert.True(Item(window, "Hopper Mode").IsChecked);
        foreach (string hopper in new[] { "New Hopper Program…", "Hopper" })
            Assert.True(Item(window, hopper).IsVisible, hopper);
        foreach (string asm in new[] { "New Applet…", "New ROM Program…", "Listing", "Save .hex on Build", "Run Mode", "Board", "Install /bin", "Install /usr", "Quick Reference", "Hopper Assembly", "BIOS API" })
            Assert.False(Item(window, asm).IsVisible, asm);
        foreach (string both in new[] { "Build", "Start Debugging", "Step Into", "Toggle Breakpoint", "Board Files…", "Copy File to Board…" })
            Assert.True(Item(window, both).IsVisible, both);
        // with no Hopper files open before, it opens the Hello sample
        Assert.EndsWith(Path.Combine("Hopper", "Samples", "Hello.hs"), window.ActiveDocumentPath);

        window.SetHopperMode(false).Wait();
        Assert.False(Item(window, "Hopper Mode").IsChecked);
        Assert.False(Item(window, "New Hopper Program…").IsVisible);
        Assert.True(Item(window, "Install /bin").IsVisible);
        Assert.Null(window.ActiveDocumentPath);                   // Hopper's files went with its mode
        Assert.Contains(SavedSettings.Current.HopperOpenFiles, f => f.EndsWith("Hello.hs", StringComparison.Ordinal));
        window.Close();
    }

    [AvaloniaFact]
    public void EachModeBuildsOnlyItsOwnPrograms()
    {
        string hs = HopperWindowTests.ProgramOnDisk("Hi", "program Hi\n{\n    uses \"/Source/System/IO\"\n    Hopper() { IO.WriteLn(\"hi\"); }\n}\n");
        var window = Open(hopperMode: false, hs);
        Assert.Null(window.Build());
        Assert.Null(window.LastHopperBuild);
        Assert.Contains(window.Messages, m => m.Level == MessageLevel.Error && m.Text.Contains("it builds in Hopper mode", StringComparison.Ordinal));
        window.Close();

        string asm = Path.Combine(TestPaths.TempFolder(), "Tiny.asm");
        File.WriteAllText(asm, "program Tiny\n{\n    Hopper()\n    {\n    }\n}\n");
        window = Open(hopperMode: true, asm);
        Assert.Null(window.Build());
        Assert.Contains(window.Messages, m => m.Level == MessageLevel.Error && m.Text.Contains("Hopper mode builds Hopper", StringComparison.Ordinal));
        window.Close();

        window = Open(hopperMode: true, hs);
        window.Build();
        Assert.NotNull(window.LastHopperBuild);
        window.Close();
    }
}
