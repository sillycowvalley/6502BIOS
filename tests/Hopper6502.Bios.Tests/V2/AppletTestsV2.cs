using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V2;

/// <summary>Every applet that runs on v1, unchanged, on the v2 board.</summary>
public class AppletTestsV2
{
    private readonly ITestOutputHelper log;

    public AppletTestsV2(ITestOutputHelper log) { this.log = log; }

    private static byte[] Sample(string relative) => File.ReadAllBytes(TestPaths.Repo(Path.Combine("Applets", relative)));

    private string Run(BoardConsole m, string line, long maxCycles = 2_000_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine($"> {line}\n{text}");
        return text;
    }

    private static BiosMachineV2 With(params (string Name, string Applet)[] applets)
    {
        var m = new BiosMachineV2(boot: false);
        foreach (var (name, applet) in applets) m.Disk.Write(name, Builds.Applet(applet).Image, true);
        return m;
    }

    [Fact]
    public void VasmAssemblesASampleAndTheVmRunsItByName()
    {
        var m = new BiosMachineV2(boot: false);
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
    /// header: it finds a device at 0x3C (an EEPROM model stands in for the OLED), lights PA0 while
    /// PA1 is held low, and a key ends it with the LED off.
    /// </summary>
    [Theory]
    [InlineData(14_000_000, true)]
    [InlineData(8_000_000, true)]
    [InlineData(8_000_000, false)]
    public void BenchFindsTheI2cDeviceAndTheButtonLightsTheLed(long clockHz, bool withDevice)
    {
        var m = new BiosMachineV2(boot: false, clockHz: clockHz);
        m.Disk.Write("BENCH.COM", Builds.Applet("Tools/bench.asm").Image, true);
        if (withDevice) m.Sbc.I2c.Attach(new Hopper6502.Emu.Eeprom24AA512(0x3C));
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
}
