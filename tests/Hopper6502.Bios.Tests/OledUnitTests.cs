using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// COled (Applets/C/Runtime/COled.asm), the OLED unit of cca's programs: tests/TestData/C/OledTest.asm
/// uses it, assembled by asm on the board from /usr/include/c (as CcaTests.Card lays the card out)
/// and by the IDE's assembler, each drawing on an emulated SSD1306.
/// </summary>
public class OledUnitTests
{
    private readonly ITestOutputHelper log;

    public OledUnitTests(ITestOutputHelper log) { this.log = log; }

    private static string Source => TestPaths.Repo(Path.Combine("tests", "TestData", "C", "OledTest.asm"));

    /// <summary>Runs PROGRAM (a path on the card) with OLED attached and returns what it printed.</summary>
    private static string Run(BiosMachine m, string program)
    {
        m.Mark();
        m.Type(program + "\r");
        m.WaitFor("\n", 50_000_000);
        return m.WaitFor("$ ", 2_000_000_000).Replace("\r", "");
    }

    /// <summary>The picture OledTest.asm draws.</summary>
    private static void Check(Ssd1306 oled)
    {
        Assert.True(oled.On);
        Assert.Equal(1, oled.Frames);
        Assert.True(oled.Lit(0, 0) && oled.Lit(127, 1) && oled.Lit(9, 1) && oled.Lit(14, 0));
        Assert.False(oled.Lit(10, 0) || oled.Lit(13, 1) || oled.Lit(0, 2));
        Assert.True(oled.Lit(64, 32));
        Assert.Equal(new byte[] { 0x7F, 0x08, 0x08, 0x08, 0x7F, 0x00, 0x00, 0x41, 0x7F, 0x41 }.Select(b => (byte)(b << 4 & 0xF0)),
            oled.Column(2, 10, 10).Select(b => (byte)(b & 0xF0)));          // H then I (i shows as I), from y = 20
        Assert.Equal(new byte[] { 0x61, 0x51, 0x49, 0x45, 0x43 }.Select(b => (byte)(b << 2 & 0xFF)),
            oled.Column(6, 100, 5));                                         // z shows as Z, from y = 50
        int lit = 0;
        for (int x = 0; x < 128; x++) for (int y = 0; y < 64; y++) if (oled.Lit(x, y)) lit++;
        Assert.Equal(128 * 2 - 8 + 1 + 17 + 11 + 15, lit);                   // nothing off the screen drawn
    }

    [Fact]
    public void AsmOnTheBoardBuildsIt()
    {
        // on the card the program finds the unit where cca's programs do
        string text = File.ReadAllText(Source).Replace("\"../../../Applets/C/Runtime/COled\"", "\"/usr/include/c/coled\"");
        string file = Path.Combine(Path.GetTempPath(), "oledtest-" + Guid.NewGuid().ToString("N"), "oledtest.asm");
        Directory.CreateDirectory(Path.GetDirectoryName(file)!);
        File.WriteAllText(file, text);
        var m = CcaTests.Card(file);
        Directory.Delete(Path.GetDirectoryName(file)!, true);
        var oled = new Ssd1306();
        oled.Scribble();
        m.Sbc.I2c.Attach(oled);

        m.Mark();
        m.Type("asm oledtest\r");
        string asm = m.WaitFor("/c $ ", 20_000_000_000).Replace("\r", "");
        log.WriteLine(asm);
        Assert.Contains("oledtest: ", asm);
        Assert.Contains(" bytes", asm);

        Assert.Contains("1\n", Run(m, "/c/oledtest"));
        log.WriteLine(oled.Picture(0, 128, 8));
        Check(oled);
    }

    [Fact]
    public void TheIdeBuildDrawsTheSame()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("oledtest", Builds.Get(Source).Image, true);
        var oled = new Ssd1306();
        oled.Scribble();
        m.Sbc.I2c.Attach(oled);
        m.Boot();
        Assert.Contains("1\n", Run(m, "/oledtest"));
        Check(oled);
    }

    [Fact]
    public void WithoutAnOledBeginIsZero()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("oledtest", Builds.Get(Source).Image, true);
        m.Boot();
        Assert.Contains("0\n", Run(m, "/oledtest"));
    }
}
