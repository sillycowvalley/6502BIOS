using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>The applets from Applets/, uploaded with HEX or written to the disk, and run.</summary>
public class AppletTests
{
    private readonly ITestOutputHelper log;

    public AppletTests(ITestOutputHelper log) { this.log = log; }

    private static byte[] Sample(string relative) => File.ReadAllBytes(TestPaths.Repo(Path.Combine("Applets", relative)));

    private string Run(BoardConsole m, string line, long maxCycles = 2_000_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine($"$ {line}\n{text}");
        return text;
    }

    private static BiosMachine With(params (string Name, string Applet)[] applets)
    {
        var m = new BiosMachine(boot: false);
        foreach (var (name, applet) in applets) m.Disk.Write(name, Builds.Applet(applet).Image, true);
        return m;
    }

    [Fact]
    public void DotRunsAndQuitsWithEscape()
    {
        var m = With(("dot", "dot.asm"));
        m.Boot();
        m.Mark();
        m.Type("dot\r");
        m.Run(35_000_000);
        m.Type("\x1b[A\x1b[C");
        m.Run(35_000_000);
        m.Type("\x1b");
        m.Run(35_000_000);
        Assert.Contains("Goodbye!", m.WaitFor("$ ", 1_000_000_000));
    }

    [Fact]
    public void EditorSavesTypedText()
    {
        var m = With(("edit", "Editor/edit.asm"));
        m.Boot();
        m.Mark();
        m.Type("edit note.txt\r");
        m.Run(35_000_000);
        m.Type("Hello from EDIT");
        m.Run(35_000_000);
        m.Type("\x0B" + "D");
        m.WaitFor("$ ", 1_000_000_000);
        Assert.StartsWith("Hello from EDIT", Encoding.ASCII.GetString(m.Disk.Read("note.txt")));
        m.Disk.Check();
    }

    [Fact]
    public void EditorOpensAnExistingFile()
    {
        var m = With(("edit", "Editor/edit.asm"));
        m.Disk.Write("old.txt", Encoding.ASCII.GetBytes("line one\nline two\n"), false);
        m.Boot();
        m.Mark();
        m.Type("edit old.txt\r");
        m.Run(70_000_000);
        Assert.Contains("line two", m.Output);
        m.Type("\x0B" + "Q");
        m.WaitFor("$ ", 1_000_000_000);
    }

    [Theory]
    [InlineData("\x1B[11~")]                           // F1, as the IDE's console sends it
    [InlineData("\x1F")]                               // Ctrl+? (the console's Ctrl+/)
    public void EditorShowsItsHelp(string key)
    {
        var m = With(("edit", "Editor/edit.asm"));
        m.Disk.Write("old.txt", Encoding.ASCII.GetBytes("line one\n"), false);
        m.Boot();
        m.Mark();
        m.Type("edit old.txt\r");
        m.Run(70_000_000);
        m.Mark();
        m.Type(key);
        m.WaitFor("COMMAND REFERENCE", 200_000_000);
    }

    [Fact]
    public void SysTestRunsFromTheCard()
    {
        var m = With(("systest", "SysCallTest/SysTest.asm"));
        m.Boot();
        Assert.Equal("01 [systest]0\n", Run(m, "systest"));
    }

    /// <summary>
    /// BENCH (Applets/Tools/bench.asm), the bring-up's test of the user LED, user button and I2C
    /// header: it finds the OLED at 0x3C and draws on it, lights PA0 while
    /// PA1 is held low, and a key ends it with the LED off.
    /// </summary>
    [Theory]
    [InlineData(14_000_000, true)]
    [InlineData(8_000_000, true)]
    [InlineData(8_000_000, false)]
    public void BenchFindsTheI2cDeviceAndTheButtonLightsTheLed(long clockHz, bool withDevice)
    {
        var m = new BiosMachine(boot: false, clockHz: clockHz);
        m.Disk.Write("bench", Builds.Applet("Tools/bench.asm").Image, true);
        if (withDevice) m.Sbc.I2c.Attach(new Ssd1306());
        m.Boot();
        m.Mark();
        m.Type("bench\r");
        string text = m.WaitFor("ANY KEY ENDS.\n", 4_000_000_000);
        log.WriteLine(text);
        Assert.Contains(withDevice ? "I2C: 3C\nOLED: DONE\n" : "I2C: NONE\nHOLD", text);

        m.Run(clockHz / 100);
        Assert.Equal(0, m.Sbc.Via.A.Pins & 0x01);                     // button up: LED off
        m.Sbc.Via.A.ExternalLow = 0x02;                                // the button held
        m.Run(clockHz / 100);
        Assert.Equal(1, m.Sbc.Via.A.Pins & 0x01);                     // LED on
        m.Sbc.Via.A.ExternalLow = 0x00;
        m.Run(clockHz / 100);
        Assert.Equal(0, m.Sbc.Via.A.Pins & 0x01);

        m.Sbc.Via.A.ExternalLow = 0x02;
        m.Run(clockHz / 100);
        m.Type("x");
        m.WaitFor("$ ", 1_000_000_000);
        m.Sbc.Via.A.ExternalLow = 0x00;
        Assert.Equal(0, m.Sbc.Via.A.Pins & 0x01);                     // the key turned it off
        Assert.False(m.Sbc.RomEnabled);                                // PB7 untouched
    }

    /// <summary>
    /// BENCH (Applets/Tools/bench.asm) with an SSD1306 at 0x3C sets it up as 128 x 64 and fills all
    /// of it: eight lines of 21 characters, the text on lines 1, 3 and 5 one cell in.
    /// </summary>
    [Fact]
    public void BenchFillsA128By64Oled()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bench", Builds.Applet("Tools/bench.asm").Image, true);
        var oled = new Ssd1306();
        oled.Scribble();
        m.Sbc.I2c.Attach(oled);
        m.Boot();
        m.Mark();
        m.Type("bench\r");
        string text = m.WaitFor("ANY KEY ENDS.\n", 4_000_000_000);
        m.Type("x");
        m.WaitFor("$ ", 1_000_000_000);
        Assert.Contains("I2C: 3C\nOLED: DONE\n", text);
        log.WriteLine(oled.Picture(0, 128, 8));

        Assert.Equal(new byte[] { 0x7F, 0x08, 0x08, 0x08, 0x7F, 0x00 }, oled.Column(1, 6, 6));     // H
        Assert.Equal(new byte[] { 0x46, 0x49, 0x49, 0x49, 0x31, 0x00 }, oled.Column(1, 6 * 8, 6)); // S
        Assert.Equal(new byte[] { 0x3E, 0x41, 0x41, 0x41, 0x3E, 0x00 }, oled.Column(3, 6, 6));     // O
        Assert.Equal(new byte[] { 0x3C, 0x4A, 0x49, 0x49, 0x30, 0x00 }, oled.Column(5, 6, 6));     // 6
        Assert.Equal(new byte[] { 0x42, 0x61, 0x51, 0x49, 0x46 }, oled.Column(1, 6 * 13, 5));      // the 2 of V2
        foreach (int page in new[] { 0, 2, 4, 6, 7 }) Assert.All(oled.Column(page, 0, 128), b => Assert.Equal(0, b));
        foreach (int page in Enumerable.Range(0, 8)) Assert.All(oled.Column(page, 126, 2), b => Assert.Equal(0, b));
        Assert.True(oled.On);
        Assert.Equal(0x3F, oled.Multiplex);
    }

    [Fact]
    public void AVmProgramWithoutVmIsFileNotFound()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("hello", new byte[] { (byte)'H', (byte)'B', 1, 0, 0, 0, 0, 0, 0, 0, 0, 0 }, 0x20);
        m.Boot();
        Assert.Equal("file not found\n", Run(m, "hello"));
    }
}
