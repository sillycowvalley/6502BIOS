using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>CC's OLED built-ins (Applets/C/Oled.asm) and the OLED samples, with an SSD1306 on the I2C header.</summary>
public class OledTests
{
    private const long Second = 14_000_000;
    private readonly ITestOutputHelper log;

    public OledTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>Compiles the C source on the board (with an SSD1306 attached if <paramref name="oled"/> is given).</summary>
    private BiosMachine Compile(string name, byte[] source, Ssd1306? oled)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/cc", Builds.Applet("C/CC.asm").Image, true);
        m.Disk.Write(name + ".c", source, false);
        if (oled != null) m.Sbc.I2c.Attach(oled);
        m.Boot();
        string compile = m.Command("cc " + name, 8_000_000_000);
        log.WriteLine(compile);
        Assert.True(m.Disk.Files().Any(f => f.Name == name && f.Executable), compile);
        return m;
    }

    private static byte[] Sample(string file) => File.ReadAllBytes(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", file)));

    [Fact]
    public void TheBuiltInsDrawAndShow()
    {
        const string source =
            "void main() {\n" +
            "    printf(\"begin %d\\n\", oledBegin());\n" +
            "    oledRect(0, 0, 128, 2, 1);\n" +
            "    oledRect(10, 0, 4, 2, 0);\n" +
            "    oledPixel(64, 32, 1);\n" +
            "    oledPixel(-1, 5, 1); oledPixel(128, 5, 1); oledPixel(5, 64, 1);\n" +
            "    oledText(10, 20, \"Hi\");\n" +
            "    oledChar(100, 50, 'z');\n" +
            "    oledShow();\n" +
            "    oledClear();\n" +
            "}\n";
        var oled = new Ssd1306();
        oled.Scribble();
        var m = Compile("draw", Encoding.ASCII.GetBytes(source), oled);
        Assert.Contains("begin 1", m.Command("draw", 2_000_000_000));
        log.WriteLine(oled.Picture(0, 128, 8));

        Assert.True(oled.On);
        Assert.Equal(1, oled.Frames);
        Assert.True(oled.Lit(0, 0) && oled.Lit(127, 1) && oled.Lit(9, 1) && oled.Lit(14, 0));
        Assert.False(oled.Lit(10, 0) || oled.Lit(13, 1) || oled.Lit(0, 2));
        Assert.True(oled.Lit(64, 32));
        Assert.Equal(new byte[] { 0x7F, 0x08, 0x08, 0x08, 0x7F, 0x00, 0x00, 0x41, 0x7F, 0x41 }.Select(b => (byte)(b << 4 & 0xF0)),
            oled.Column(2, 10, 10).Select(b => (byte)(b & 0xF0)));          // H then I (i shows as I), from y = 20 (page 2, bit 4)
        Assert.Equal(new byte[] { 0x61, 0x51, 0x49, 0x45, 0x43 }.Select(b => (byte)(b << 2 & 0xFF)),
            oled.Column(6, 100, 5));                                         // z shows as Z, from y = 50
        int lit = 0;
        for (int x = 0; x < 128; x++) for (int y = 0; y < 64; y++) if (oled.Lit(x, y)) lit++;
        Assert.Equal(128 * 2 - 8 + 1 + 17 + 11 + 15, lit);                   // nothing off the screen drawn
    }

    [Fact]
    public void WithoutAnOledBeginIsZero()
    {
        var m = Compile("none", Encoding.ASCII.GetBytes("void main() { printf(\"begin %d\\n\", oledBegin()); }\n"), null);
        Assert.Contains("begin 0", m.Command("none", 2_000_000_000));
    }

    [Fact]
    public void AProgramWithoutOledCallsHasNoDriver()
    {
        var m = Compile("hello", Sample("hello.c"), null);
        Assert.True(m.Disk.Read("hello").Length < 100);
    }

    [Theory]
    [InlineData("pong.c", "Pong: any key ends it")]
    [InlineData("snake.c", "Snake: any key ends it")]
    [InlineData("bounce.c", "Bounce: any key ends it")]
    public void TheGamesPlayUntilAKey(string sample, string banner)
    {
        var oled = new Ssd1306();
        string name = Path.GetFileNameWithoutExtension(sample);
        var m = Compile(name, Sample(sample), oled);
        m.Mark();
        m.Type(name + "\r");
        m.Run(Second * 2);
        string first = oled.Picture(0, 128, 8);
        int frames = oled.Frames;
        m.Run(Second * 2);
        string second = oled.Picture(0, 128, 8);
        log.WriteLine(first);
        log.WriteLine(second);
        log.WriteLine($"{oled.Frames - frames} frames in 2 seconds");
        Assert.True(oled.Frames - frames >= 20, $"{oled.Frames - frames} frames in 2 seconds");
        Assert.NotEqual(first, second);
        m.Type("x");
        string text = m.WaitFor("$ ", Second);
        Assert.Contains(banner, text);
        m.Disk.Check();
    }
}
