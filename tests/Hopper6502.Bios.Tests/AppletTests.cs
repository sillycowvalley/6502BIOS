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
        log.WriteLine($"> {line}\n{text}");
        return text;
    }

    private static BiosMachine With(params (string Name, string Applet)[] applets)
    {
        var m = new BiosMachine(boot: false);
        foreach (var (name, applet) in applets) m.Disk.Write(name, Builds.Applet(applet).Image, true);
        return m;
    }

    [Fact]
    public void VasmAssemblesASampleAndTheVmRunsItByName()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("HELLO.VMA", Sample("VM/Samples/Hello.vma"), false);   // before boot: the BIOS keeps the free count
        m.Boot();
        Assert.DoesNotContain("BAD", m.UploadHex("VASM", Builds.Applet("VM/vasm.asm").ToIntelHex()));
        Assert.DoesNotContain("BAD", m.UploadHex("VM", Builds.Applet("VM/VM.asm").ToIntelHex()));
        Assert.Contains("Created", Run(m, "VASM HELLO"));
        Assert.Contains("Hello, World!", Run(m, "HELLO"));
        Assert.Contains("Hello, World!", Run(m, "VM HELLO"));
        Assert.Contains("Hello, World!", Run(m, "HELLO.BIN"));
        m.Disk.Check();
        Assert.Contains("MEMORY 54526 BYTES FREE", Run(m, "MEM"));
    }

    [Theory]
    [InlineData("test.vma")]
    [InlineData("noel.vma")]
    public void VasmAndVmRunTheOtherSamples(string sample)
    {
        var m = With(("VASM.COM", "VM/vasm.asm"), ("VM.COM", "VM/VM.asm"));
        string name = Path.GetFileNameWithoutExtension(sample).ToUpperInvariant();
        m.Disk.Write(name + ".VMA", Sample("VM/Samples/" + sample), false);
        m.Boot();
        Assert.Contains("Created", Run(m, "VASM " + name, 4_000_000_000));
        string text = Run(m, name, 8_000_000_000);
        Assert.DoesNotContain("Bad Binary", text);
        Assert.DoesNotContain("not found", text);
        m.Disk.Check();
    }

    [Theory]
    [InlineData("hello.c", "", "Hello World!")]
    [InlineData("Fibo.c", "", "Fibo(10) = 55")]
    [InlineData("Loop.c", "", "10000")]
    [InlineData("Args.c", " ONE", "Argument:   ONE")]
    public void CcCompilesSamplesAndTheyRun(string sample, string args, string expected)
    {
        var m = With(("CC.COM", "C/CC.asm"));
        string name = Path.GetFileNameWithoutExtension(sample).ToUpperInvariant();
        m.Disk.Write(name + ".C", Sample("C/Samples/" + sample), false);
        m.Boot();
        string compile = Run(m, "CC " + name, 8_000_000_000);
        Assert.True(m.Disk.Files().Any(f => f.Name == name + ".COM"), compile);
        Assert.Contains(expected, Run(m, name + args, 8_000_000_000));
        m.Disk.Check();
    }

    [Fact]
    public void CcCompilesTypeAndTheProgramRuns()
    {
        var m = With(("CC.COM", "C/CC.asm"));
        m.Disk.Write("TYPE.C", Sample("C/Tools/Type.c"), false);
        m.Boot();
        string text = Run(m, "CC TYPE", 4_000_000_000);
        Assert.True(m.Disk.Files().Any(f => f.Name == "TYPE.COM" && f.Executable), text);
        Assert.Contains("FILE* fp = fopen(arg, \"r\");", Run(m, "TYPE TYPE.C").Replace("\r", ""));
        m.Disk.Check();
    }

    [Fact]
    public void DotRunsAndQuitsWithEscape()
    {
        var m = With(("DOT.COM", "dot.asm"));
        m.Boot();
        m.Mark();
        m.Type("DOT\r");
        m.Run(35_000_000);
        m.Type("\x1b[A\x1b[C");
        m.Run(35_000_000);
        m.Type("\x1b");
        m.Run(35_000_000);
        Assert.Contains("Goodbye!", m.WaitFor("> ", 1_000_000_000));
    }

    [Fact]
    public void NrlBenchmarkRuns()
    {
        var m = With(("NRL.COM", "NRL.asm"));
        m.Boot();
        string text = Run(m, "NRL", 8_000_000_000);
        Assert.Contains("Noel's RetroLab Benchmark", text);
        Assert.Contains(" ms", text);
    }

    [Fact]
    public void EditorSavesTypedText()
    {
        var m = With(("EDIT.COM", "Editor/edit.asm"));
        m.Boot();
        m.Mark();
        m.Type("EDIT NOTE.TXT\r");
        m.Run(35_000_000);
        m.Type("Hello from EDIT");
        m.Run(35_000_000);
        m.Type("\x0B" + "D");
        m.WaitFor("> ", 1_000_000_000);
        Assert.StartsWith("Hello from EDIT", Encoding.ASCII.GetString(m.Disk.Read("NOTE.TXT")));
        m.Disk.Check();
    }

    [Fact]
    public void EditorOpensAnExistingFile()
    {
        var m = With(("EDIT.COM", "Editor/edit.asm"));
        m.Disk.Write("OLD.TXT", Encoding.ASCII.GetBytes("line one\nline two\n"), false);
        m.Boot();
        m.Mark();
        m.Type("EDIT OLD.TXT\r");
        m.Run(70_000_000);
        Assert.Contains("line two", m.Output);
        m.Type("\x0B" + "Q");
        m.WaitFor("> ", 1_000_000_000);
    }

    [Fact]
    public void SysTestRunsFromTheCard()
    {
        var m = With(("SYSTEST.COM", "SysCallTest/SysTest.asm"));
        m.Boot();
        Assert.Equal("01 [SYSTEST]0\n", Run(m, "SYSTEST"));
    }

    /// <summary>
    /// BENCH (Applets/Tools/bench.asm), the bring-up's test of the user LED, user button and I2C
    /// header: it finds the OLED at 0x3C, lights PA0 while
    /// PA1 is held low, and a key ends it with the LED off.
    /// </summary>
    [Theory]
    [InlineData(14_000_000, true)]
    [InlineData(8_000_000, true)]
    [InlineData(8_000_000, false)]
    public void BenchFindsTheI2cDeviceAndTheButtonLightsTheLed(long clockHz, bool withDevice)
    {
        var m = new BiosMachine(boot: false, clockHz: clockHz);
        m.Disk.Write("BENCH.COM", Builds.Applet("Tools/bench.asm").Image, true);
        if (withDevice) m.Sbc.I2c.Attach(new Ssd1306());
        m.Boot();
        m.Mark();
        m.Type("BENCH\r");
        string text = m.WaitFor("ANY KEY ENDS.\n", 4_000_000_000);
        log.WriteLine(text);
        Assert.Contains(withDevice ? "I2C: 3C\n" : "I2C: NONE\n", text);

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
        m.Type("X");
        m.WaitFor("> ", 1_000_000_000);
        m.Sbc.Via.A.ExternalLow = 0x00;
        Assert.Equal(0, m.Sbc.Via.A.Pins & 0x01);                     // the key turned it off
        Assert.False(m.Sbc.RomEnabled);                                // PB7 untouched
    }

    /// <summary>
    /// OLED (Applets/Tools/oled.asm) sets up a 128 x 64 SSD1306 and fills all of it: eight lines
    /// of 21 characters, the text on lines 1, 3 and 5 one cell in.
    /// </summary>
    [Fact]
    public void OledFillsA128By64Display()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("OLED.COM", Builds.Applet("Tools/oled.asm").Image, true);
        var oled = new Ssd1306();
        oled.Scribble();
        m.Sbc.I2c.Attach(oled);
        m.Boot();
        Assert.Equal("OLED: DONE\n", Run(m, "OLED"));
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
    public void OledSaysNoneWithNothingOnTheHeader()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("OLED.COM", Builds.Applet("Tools/oled.asm").Image, true);
        m.Boot();
        Assert.Equal("OLED: NONE\n", Run(m, "OLED"));
    }

    /// <summary>An SSD1306's commands and memory, as far as OLED uses them (horizontal addressing).</summary>
    private sealed class Ssd1306 : Hopper6502.Emu.II2cDevice
    {
        private readonly byte[] ram = new byte[8 * 128];
        private int first = -1, control, pending, command;
        private readonly List<byte> args = new();
        private int columnStart, columnEnd = 127, pageStart, pageEnd = 7, col, pg;

        public byte Address => 0x3C;
        public bool On { get; private set; }
        public int Multiplex { get; private set; } = 0x3F;

        public bool Start(bool read) { first = -1; return true; }

        public bool Write(byte value)
        {
            if (first < 0) { first = value; control = value; return true; }
            if ((control & 0x40) != 0)
            {
                ram[pg * 128 + col] = value;
                if (++col > columnEnd) { col = columnStart; if (++pg > pageEnd) pg = pageStart; }
                return true;
            }
            if (pending > 0)
            {
                args.Add(value);
                if (--pending == 0) Apply();
                return true;
            }
            command = value;
            args.Clear();
            pending = value switch { 0x21 or 0x22 => 2, 0xD5 or 0xA8 or 0xD3 or 0x8D or 0x20 or 0xDA or 0x81 or 0xD9 or 0xDB => 1, _ => 0 };
            if (pending == 0) Apply();
            return true;
        }

        private void Apply()
        {
            switch (command)
            {
                case 0xAE: On = false; break;
                case 0xAF: On = true; break;
                case 0xA8: Multiplex = args[0]; break;
                case 0x21: columnStart = col = args[0]; columnEnd = args[1]; break;
                case 0x22: pageStart = pg = args[0]; pageEnd = args[1]; break;
            }
        }

        public byte Read() => 0xFF;
        public void Stop() { }

        /// <summary>Power-up noise: the memory holds what it likes until it is written.</summary>
        public void Scribble() => new Random(1).NextBytes(ram);

        public byte[] Column(int page, int column, int count) => ram.Skip(page * 128 + column).Take(count).ToArray();

        public string Picture(int column, int width, int pages)
        {
            var text = new System.Text.StringBuilder();
            for (int row = 0; row < pages * 8; row++)
            {
                for (int c = column; c < column + width; c++) text.Append((ram[row / 8 * 128 + c] >> (row % 8) & 1) != 0 ? '#' : '.');
                text.Append('\n');
            }
            return text.ToString();
        }
    }

    [Fact]
    public void VmWithoutVmComIsFileNotFound()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("HELLO.BIN", new byte[] { (byte)'V', (byte)'M', (byte)'B', 0, 0, 0 }, false);
        m.Boot();
        Assert.Equal("FILE NOT FOUND\n", Run(m, "HELLO"));
    }
}
