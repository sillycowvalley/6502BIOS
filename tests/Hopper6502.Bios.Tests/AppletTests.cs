using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>The applets from Applets/, uploaded with HEX or written to the disk, and run.</summary>
public class AppletTests
{
    private readonly ITestOutputHelper log;

    public AppletTests(ITestOutputHelper log) { this.log = log; }

    private static byte[] Sample(string relative) => File.ReadAllBytes(TestPaths.Repo(Path.Combine("Applets", relative)));

    private string Run(BiosMachine m, string line, long maxCycles = 1_000_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine($"> {line}\n{text}");
        return text;
    }

    private void Upload(BiosMachine m, string name, string applet)
    {
        var result = Builds.Applet(applet);
        log.WriteLine($"{name}: {result.Size} bytes");
        string text = m.UploadHex(name, result.ToIntelHex());
        Assert.DoesNotContain("BAD", text);
        Assert.Equal(result.Image, m.Disk.Read(name + ".COM"));
    }

    [Fact]
    public void VasmAssemblesASampleAndTheVmRunsItByName()
    {
        var m = new BiosMachine();
        Upload(m, "VASM", "VM/vasm.asm");
        Upload(m, "VM", "VM/VM.asm");
        m.Disk.Write("HELLO.VMA", Sample("VM/Samples/Hello.vma"), false);

        string text = Run(m, "VASM HELLO");
        Assert.Contains("Created", text);
        Assert.Contains(m.Disk.Files(), f => f.Name == "HELLO.BIN");

        Assert.Contains("Hello, World!", Run(m, "HELLO"));          // NAME.BIN runs through VM.COM
        Assert.Contains("Hello, World!", Run(m, "VM HELLO"));
        Assert.Contains("Hello, World!", Run(m, "HELLO.BIN"));
        m.Disk.Check();
        Assert.Contains("MEMORY 54526 BYTES FREE", Run(m, "MEM"));    // the heap is back
    }

    [Theory]
    [InlineData("test.vma")]
    [InlineData("noel.vma")]
    public void VasmAndVmRunTheOtherSamples(string sample)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("VASM.COM", Builds.Applet("VM/vasm.asm").Image, true);
        m.Disk.Write("VM.COM", Builds.Applet("VM/VM.asm").Image, true);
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
        var m = new BiosMachine(boot: false);
        m.Disk.Write("CC.COM", Builds.Applet("C/CC.asm").Image, true);
        string name = Path.GetFileNameWithoutExtension(sample).ToUpperInvariant();
        m.Disk.Write(name + ".C", Sample("C/Samples/" + sample), false);
        m.Boot();
        string compile = Run(m, "CC " + name, 8_000_000_000);
        Assert.True(m.Disk.Files().Any(f => f.Name == name + ".COM"), compile);
        string text = Run(m, name + args, 8_000_000_000);
        Assert.Contains(expected, text);
        m.Disk.Check();
    }

    [Fact]
    public void DotRunsAndQuitsWithEscape()
    {
        var m = new BiosMachine();
        Upload(m, "DOT", "dot.asm");
        m.Mark();
        m.Type("DOT\r");
        m.Run(20_000_000);
        m.Type("\x1b[A\x1b[C");                                  // up, right
        m.Run(20_000_000);
        m.Type("\x1b");
        m.Run(20_000_000);                                          // a lone ESC ends it
        Assert.Contains("Goodbye!", m.WaitFor("> ", 1_000_000_000));
    }

    [Fact]
    public void NrlBenchmarkRuns()
    {
        var m = new BiosMachine();
        Upload(m, "NRL", "../Benchmarks/NRL.asm");
        string text = Run(m, "NRL", 8_000_000_000);
        Assert.Contains("Noel's RetroLab Benchmark", text);
        Assert.Contains(" ms", text);
    }

    [Fact]
    public void VmWithoutVmComIsFileNotFound()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("HELLO.BIN", new byte[] { (byte)'V', (byte)'M', (byte)'B', 0, 0, 0 }, false);
        m.Boot();
        Assert.Equal("FILE NOT FOUND\n", Run(m, "HELLO"));
    }

    [Fact]
    public void CcCompilesTypeAndTheProgramRuns()
    {
        var m = new BiosMachine();
        Upload(m, "CC", "C/CC.asm");
        byte[] source = Sample("C/Tools/Type.c");
        m.Disk.Write("TYPE.C", source, false);

        string text = Run(m, "CC TYPE", 4_000_000_000);
        var type = m.Disk.Files().SingleOrDefault(f => f.Name == "TYPE.COM");
        Assert.True(type != null, text);
        Assert.True(type!.Executable);

        string listing = Run(m, "TYPE TYPE.C");
        Assert.Contains("FILE* fp = fopen(arg, \"r\");", listing.Replace("\r", ""));
        m.Disk.Check();
    }

    [Fact]
    public void EditorSavesTypedText()
    {
        var m = new BiosMachine();
        Upload(m, "EDIT", "Editor/edit.asm");
        m.Mark();
        m.Type("EDIT NOTE.TXT\r");
        m.Run(20_000_000);                                          // draws the screen
        m.Type("Hello from EDIT");
        m.Run(20_000_000);
        m.Type("\x0B" + "D");                                       // ^K D: save and exit
        m.WaitFor("> ", 1_000_000_000);
        var note = m.Disk.Files().SingleOrDefault(f => f.Name == "NOTE.TXT");
        Assert.True(note != null, m.Output[^Math.Min(2000, m.Output.Length)..]);
        Assert.StartsWith("Hello from EDIT", Encoding.ASCII.GetString(m.Disk.Read("NOTE.TXT")));
        m.Disk.Check();
    }

    [Fact]
    public void EditorOpensAnExistingFile()
    {
        var m = new BiosMachine();
        Upload(m, "EDIT", "Editor/edit.asm");
        m.Disk.Write("OLD.TXT", Encoding.ASCII.GetBytes("line one\nline two\n"), false);
        m.Mark();
        m.Type("EDIT OLD.TXT\r");
        m.Run(40_000_000);
        Assert.Contains("line two", m.Output);
        m.Type("\x0B" + "Q");                                       // ^K Q: quit
        m.WaitFor("> ", 1_000_000_000);
    }
}
