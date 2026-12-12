using System.Text;
using Avalonia.Headless;
using Avalonia.Headless.XUnit;
using Avalonia.Threading;
using Hopper6502.Asm;

namespace Hopper6502.IdeTests;

public class TemplatesTests
{
    private static string? Read(string p) => File.Exists(p) ? File.ReadAllText(p) : null;
    private static string Applets => Path.Combine(TestPaths.Root, "Applets");

    [Theory]
    [InlineData("Hello", true)]
    [InlineData("A1", true)]
    [InlineData("1A", false)]
    [InlineData("my_prog", false)]
    [InlineData("", false)]
    public void Names(string name, bool valid) => Assert.Equal(valid, Templates.IsValidName(name));

    [Fact]
    public void AnAppletOutsideTheRepositoryGetsItsOwnSystemUnits()
    {
        string folder = TestPaths.TempFolder();
        var (path, copied) = Templates.CreateApplet(folder, "Greeter", Applets);
        Assert.Equal(2, copied.Count);
        Assert.True(File.Exists(Path.Combine(folder, "Applets", "System", "Print.asm")));
        Assert.True(File.Exists(Path.Combine(folder, "Interface", "ZeroPage.asm")));
        Assert.Contains("uses \"Applets/System/Print\"", File.ReadAllText(path));
        var result = BuildService.Build(path, Read);
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.True(result.IsApplet);

        // a second one in the same folder uses the same copies
        var (second, again) = Templates.CreateApplet(folder, "Second", Applets);
        Assert.Empty(again);
        Assert.True(BuildService.Build(second, Read).Success);
        Assert.Throws<IOException>(() => Templates.CreateApplet(folder, "Greeter", Applets));
    }

    [Fact]
    public void AnAppletInsideTheAppletsFolderUsesTheSystemUnitsThere()
    {
        string folder = Path.Combine(Applets, "IdeTest" + Guid.NewGuid().ToString("N")[..8]);
        try
        {
            var (path, copied) = Templates.CreateApplet(folder, "Inside", Applets);
            Assert.Empty(copied);
            Assert.Contains("uses \"../System/Print\"", File.ReadAllText(path));
            Assert.True(BuildService.Build(path, Read).Success);
        }
        finally
        {
            if (Directory.Exists(folder)) Directory.Delete(folder, recursive: true);
        }
    }

    [Theory]
    [InlineData("old")]
    [InlineData("new")]
    public void TheAppletRunsOnTheBios(string bios)
    {
        string folder = TestPaths.TempFolder();
        var (path, _) = Templates.CreateApplet(folder, "Greeter", Applets);
        var result = BuildService.Build(path, Read);
        using var board = new Board(bios: bios);
        board.Uploader = new AppletUploader("GREETER", result.ToIntelHex(), formatFirst: true);
        board.RunUntil(() => board.Output.ToString().Contains("Hello from Greeter!"));
    }

    [Fact]
    public void TheRomProgramRunsWithoutABios()
    {
        string path = Templates.CreateRomProgram(TestPaths.TempFolder(), "HelloRom");
        var result = BuildService.Build(path, Read);
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.False(result.IsApplet);
        Assert.Equal(0xE000, result.Origin);
        using var session = new EmulatorSession(BoardConfig.RamFor(result.Origin));
        session.LoadRom(result.Image, result.Origin);
        session.Reset();
        Assert.Equal(StopReason.Halted, session.RunForCycles(1_000_000));
        Assert.Equal("Hello from HelloRom!\n", Encoding.ASCII.GetString(session.TakeOutput().ToArray()));
    }

    [Fact]
    public void TheRomProgramRunsOnTheV3Board()
    {
        string path = Templates.CreateRomProgram(TestPaths.TempFolder(), "HelloRom");
        var result = BuildService.Build(path, Read, AssemblerOptions.HopperSbcDefinesFor(3));
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Contains("HOPPER_V3", result.Defines);
        using var session = new EmulatorSession(Hopper6502.Emu.BoardModel.V3);
        session.LoadRom(result.Image, result.Origin);
        session.Reset();
        Assert.Equal(StopReason.Halted, session.RunForCycles(1_000_000));
        Assert.Equal("Hello from HelloRom!\n", Encoding.ASCII.GetString(session.TakeOutput().ToArray()));
    }

    [Theory]
    [InlineData(14)]
    [InlineData(8)]
    public void TheRomProgramRunsOnTheV2Board(int megahertz)
    {
        string path = Templates.CreateRomProgram(TestPaths.TempFolder(), "HelloRom");
        long clock = megahertz * 1_000_000L;
        var result = BuildService.Build(path, Read, AssemblerOptions.HopperSbcDefinesFor(2, clock));
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Contains("UART_16C550", result.Defines);
        Assert.Contains(megahertz == 14 ? "CPU_14MHZ" : "CPU_8MHZ", result.Defines);
        using var session = new EmulatorSession(Hopper6502.Emu.BoardModel.V2, clockHz: clock);
        session.LoadRom(result.Image, result.Origin);
        session.Reset();
        Assert.Equal(StopReason.Halted, session.RunForCycles(1_000_000));
        Assert.Equal("Hello from HelloRom!\n", Encoding.ASCII.GetString(session.TakeOutput().ToArray()));
        Assert.True(session.WaitCycles > 0);
    }
}

public class QuickReferenceTests
{
    private static List<DocBlock> Docs() =>
        QuickReference.Pages.SelectMany(n => QuickReference.Parse(File.ReadAllText(Path.Combine(TestPaths.Root, "Docs", n)))).ToList();

    [Fact]
    public void ParsesTheBlocks()
    {
        var blocks = QuickReference.Parse("# Title\n\nSome `code` and **bold**\ntext.\n\n| A | B |\n|---|---|\n| `x\\|y` | 2 |\n\n```\nLDA #1\n```\n- one\n  more\n---\n");
        Assert.Equal(new[] { DocBlockKind.Heading1, DocBlockKind.Paragraph, DocBlockKind.Table, DocBlockKind.Code, DocBlockKind.Bullet, DocBlockKind.Rule },
            blocks.Select(b => b.Kind));
        Assert.Equal("Some `code` and **bold** text.", blocks[1].Text);
        Assert.Equal(new[] { "A", "B" }, blocks[2].Rows![0]);
        Assert.Equal(new[] { "`x|y`", "2" }, blocks[2].Rows![1]);
        Assert.Equal("LDA #1", blocks[3].Text);
        Assert.Equal("one more", blocks[4].Text);
        Assert.Equal(new[] { ("Some ", false), ("code", true), (" and bold text.", false) }, QuickReference.Inline(blocks[1].Text));
    }

    [Fact]
    public void FindsEntriesForF1()
    {
        var blocks = Docs();
        int call = QuickReference.Find(blocks, "SerialWriteChar");
        Assert.True(call >= 0);
        Assert.Contains(blocks[call].Rows!, r => r.Any(c => c.Contains("**SerialWriteChar**")));
        Assert.Equal(call, QuickReference.Find(blocks, "Serial.WriteChar"));   // the applet wrapper's name
        int keyword = QuickReference.Find(blocks, "switch");
        Assert.Contains("`switch`", blocks[keyword].Text);
        Assert.Equal("Instructions", blocks[QuickReference.Find(blocks, "LDA")].Text);
        Assert.Equal(-1, QuickReference.Find(blocks, "NoSuchThingAtAll"));
    }

    [Fact]
    public void ShowsTheShellCommands()
    {
        var blocks = Docs();
        Assert.Contains(blocks, b => b.Kind == DocBlockKind.Heading2 && b.Text == "Built-in commands");
        int dir = QuickReference.Find(blocks, "DIR");
        Assert.True(dir >= 0);
        Assert.Contains(blocks[dir].Rows!, r => r[0] == "`DIR`" && r[1].StartsWith("List the current folder", StringComparison.Ordinal));
        foreach (string command in new[] { "DEL path", "CD path", "HEX path", "MEM", "FORMAT", "CLS", "EXIT" })
            Assert.Contains(blocks[dir].Rows!, r => r[0] == $"`{command}`");
    }

    [AvaloniaFact]
    public void TheWindowShowsTheDocs()
    {
        var pages = QuickReference.Pages.Select(n => (n, File.ReadAllText(Path.Combine(TestPaths.Root, "Docs", n))));
        var window = new QuickReferenceWindow(pages);
        window.Show();
        Dispatcher.UIThread.RunJobs();
        Assert.True(window.Find("FOpen"));
        Assert.True(window.Find("FORMAT"));
        Assert.True(window.ShownBlock >= 0);
        Assert.False(window.Find("NoSuchThingAtAll"));
        window.Find("if");
        Dispatcher.UIThread.RunJobs();
        AvaloniaHeadlessPlatform.ForceRenderTimerTick();
        string folder = Environment.GetEnvironmentVariable("HOPPER6502_SCREENSHOTS") ?? Path.Combine(AppContext.BaseDirectory, "screenshots");
        Directory.CreateDirectory(folder);
        window.CaptureRenderedFrame()?.Save(Path.Combine(folder, "quick-reference.png"));
        window.Close();
    }
}
