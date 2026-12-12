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
    public void VasmAssemblesASampleAndTheVmRunsItByName()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("hello.vma", Sample("VM/Samples/Hello.vma"), false);   // before boot: the BIOS keeps the free count
        m.Boot();
        Assert.DoesNotContain("bad", m.UploadHex("/bin/vasm", Builds.Applet("VM/vasm.asm").ToIntelHex()));
        Assert.DoesNotContain("bad", m.UploadHex("/bin/vm", Builds.Applet("VM/VM.asm").ToIntelHex()));
        Assert.Contains("Created", Run(m, "vasm hello"));
        var program = m.Disk.Files().Single(f => f.Name == "hello");          // a VM program: the VM flag, no extension
        Assert.False(program.Executable);
        Assert.Contains("Hello, World!", Run(m, "hello"));                    // the shell runs it through vm
        Assert.Contains("Hello, World!", Run(m, "vm hello"));
        m.Disk.Check();
        Assert.Contains("memory 54526 bytes free", Run(m, "mem"));
    }

    [Theory]
    [InlineData("test.vma")]
    [InlineData("noel.vma")]
    public void VasmAndVmRunTheOtherSamples(string sample)
    {
        var m = With(("bin/vasm", "VM/vasm.asm"), ("bin/vm", "VM/VM.asm"));
        string name = Path.GetFileNameWithoutExtension(sample);
        m.Disk.Write(name + ".vma", Sample("VM/Samples/" + sample), false);
        m.Boot();
        Assert.Contains("Created", Run(m, "vasm " + name, 4_000_000_000));
        string text = Run(m, name, 8_000_000_000);
        Assert.DoesNotContain("Bad Binary", text);
        Assert.DoesNotContain("not found", text);
        m.Disk.Check();
    }

    [Fact]
    public void VmAddToLocalAndCompareAndBranch()
    {
        // ADDLW with a carry into the high byte; BGTWF taken and not taken (high bytes differ,
        // equal, less); a BLEWR loop across a page from 0x00FE to 0x0101 (four passes)
        const string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n.MAIN\n    ENTER 2\n" +
            "    PUSHW 0x01FF\n    POPLW 0\n    PUSHW 0x0101\n    ADDLW 0\n" +
            "    PUSHLW 0\n    PUSHW 0x0300\n    EQW\n    BZF t1\n    PUSHB 65\n    POPA\n    SYSCALL Print.Char\nt1:\n" +
            "    PUSHW 0x0100\n    PUSHW 0x00FF\n    BGTWF t2\n    PUSHB 120\n    POPA\n    SYSCALL Print.Char\nt2:\n" +
            "    PUSHB 66\n    POPA\n    SYSCALL Print.Char\n" +
            "    PUSHW 0x1234\n    PUSHW 0x1234\n    BGTWF t3\n    PUSHB 67\n    POPA\n    SYSCALL Print.Char\nt3:\n" +
            "    PUSHW 0x00FF\n    PUSHW 0x0100\n    BGTWF t4\n    PUSHB 68\n    POPA\n    SYSCALL Print.Char\nt4:\n" +
            "    PUSHW 0x00FE\n    POPLW 0\nl5:\n    PUSHB 69\n    POPA\n    SYSCALL Print.Char\n    INCLW 0\n" +
            "    PUSHLW 0\n    PUSHW 0x0101\n    BLEWR l5\n" +
            "    PUSHW 0xFFFF\n    PUSHW 0x0001\n    BGTWF t6\n    PUSHB 120\n    POPA\n    SYSCALL Print.Char\nt6:\n" +
            "    PUSHB 33\n    POPA\n    SYSCALL Print.Char\n    SYSCALL Print.NewLine\n" +
            "    DROPW\n    LEAVE\n    HALT\n";
        var m = With(("bin/vasm", "VM/vasm.asm"), ("bin/vm", "VM/VM.asm"));
        m.Disk.Write("ops.vma", Encoding.ASCII.GetBytes(source), false);
        m.Boot();
        Assert.Contains("Created", Run(m, "vasm ops", 4_000_000_000));
        Assert.Contains("ABCDEEEE!", Run(m, "ops"));
        m.Disk.Check();
    }

    /// <summary>Assembles a VM program with vasm on the board and returns what it prints.</summary>
    private string RunVm(string source, string name = "prog")
    {
        var m = With(("bin/vasm", "VM/vasm.asm"), ("bin/vm", "VM/VM.asm"));
        m.Disk.Write(name + ".vma", Encoding.ASCII.GetBytes(source), false);
        m.Boot();
        Assert.Contains("Created", Run(m, "vasm " + name, 4_000_000_000));
        string text = Run(m, name).Replace("\r", "");
        m.Disk.Check();
        return text;
    }

    [Fact]
    public void VmLocalPointersAndLocalOperands()
    {
        // ADDLL with a carry into the high byte; BGTLF taken and not taken (operands with and
        // without commas); a BLELR loop across a page from 0x00FE to 0x0101 (four passes);
        // WRITEBL and READBL through a pointer held in a local
        const string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n.DATA\n    S \"XY\"\n.MAIN\n    ENTER 6\n" +
            "    PUSHW 0x01FF\n    POPLW 0\n    PUSHW 0x0101\n    POPLW -2\n    ADDLL 0 -2\n" +
            "    PUSHLW 0\n    PUSHW 0x0300\n    EQW\n    BZF t1\n    PUSHB 65\n    POPA\n    SYSCALL Print.Char\nt1:\n" +
            "    BGTLF 0, -2, t2\n    PUSHB 120\n    POPA\n    SYSCALL Print.Char\nt2:\n" +
            "    PUSHB 66\n    POPA\n    SYSCALL Print.Char\n" +
            "    PUSHLW 0\n    POPLW -2\n    BGTLF 0 -2 t3\n    PUSHB 67\n    POPA\n    SYSCALL Print.Char\nt3:\n" +
            "    PUSHW 0x00FE\n    POPLW 0\n    PUSHW 0x0101\n    POPLW -2\n" +
            "l4:\n    PUSHB 68\n    POPA\n    SYSCALL Print.Char\n    INCLW 0\n    BLELR 0 -2 l4\n" +
            "    PUSHD S\n    POPLW -4\n    WRITEBL -4 69\n    READBL -4\n    POPA\n    SYSCALL Print.Char\n" +
            "    PUSHB 33\n    POPA\n    SYSCALL Print.Char\n    SYSCALL Print.NewLine\n" +
            "    DROPW\n    DROPW\n    DROPW\n    LEAVE\n    HALT\n";
        Assert.Contains("ABCDDDDE!\n", RunVm(source));
    }

    [Fact]
    public void VasmPrintsOnlyItsBannerAndResult()
    {
        var m = With(("bin/vasm", "VM/vasm.asm"));
        m.Disk.Write("hello.vma", Sample("VM/Samples/Hello.vma"), false);
        m.Boot();
        Assert.Equal("VM Assembler v1.0\nhello Created\n", Run(m, "vasm hello", 4_000_000_000).Replace("\r", ""));
    }

    [Fact]
    public void VasmStopsCleanlyWhenMemoryRunsOut()
    {
        // thousands of labels in one function: their nodes fill the heap
        var source = new StringBuilder(".MAIN\n");
        for (int i = 0; i < 3500; i++) source.Append($"L{i:D4}:\n");
        source.Append("    HALT\n");
        var m = With(("bin/vasm", "VM/vasm.asm"));
        m.Disk.Write("big.vma", Encoding.ASCII.GetBytes(source.ToString()), false);
        m.Boot();
        string text = Run(m, "vasm big", 8_000_000_000).Replace("\r", "");
        Assert.Contains("Failed to create new label", text);
        Assert.DoesNotContain("Created", text);
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Name == "big");
        Assert.Contains("memory 54526 bytes free", Run(m, "mem"));   // the heap is whole again
        m.Disk.Check();
    }

    [Fact]
    public void VmMultiplyDivideAndModulo()
    {
        // 300 * 7 = 2100 (0x0834), 1000 / 7 = 142 (0x008E), 1000 % 7 = 6; each prints MSB then LSB
        const string source =
            ".CONST\n    Print.Hex 0x26\n    Print.NewLine 0x28\n.MAIN\n" +
            "    PUSHW 300\n    PUSHW 7\n    MULW\n    POPA\n    SYSCALL Print.Hex\n    POPA\n    SYSCALL Print.Hex\n" +
            "    PUSHW 1000\n    PUSHW 7\n    DIVW\n    POPA\n    SYSCALL Print.Hex\n    POPA\n    SYSCALL Print.Hex\n" +
            "    PUSHW 1000\n    PUSHW 7\n    MODW\n    POPA\n    SYSCALL Print.Hex\n    POPA\n    SYSCALL Print.Hex\n" +
            "    SYSCALL Print.NewLine\n    HALT\n";
        Assert.Contains("0834008E0006\n", RunVm(source));
    }

    [Fact]
    public void VmWordsThroughMemory()
    {
        // WRITEW and READW: the value 0x1234 at a heap address, LSB first; then read back
        const string source =
            ".CONST\n    ZP.ACC 0x10\n    ZP.IDX 0x1A\n    Mem.Allocate 0x00\n    Print.Char 0x24\n    Print.Hex 0x26\n    Print.NewLine 0x28\n" +
            ".MAIN\n    ENTER 2\n    PUSHW 4\n    POPZW ZP.ACC\n    SYSCALL Mem.Allocate\n    PUSHZW ZP.IDX\n    POPLW 0\n" +
            "    PUSHLW 0\n    PUSHW 0x1234\n    WRITEW\n" +
            "    PUSHLW 0\n    READB\n    POPA\n    SYSCALL Print.Hex\n" +
            "    PUSHLW 0\n    PUSHW1\n    ADDW\n    READB\n    POPA\n    SYSCALL Print.Hex\n" +
            "    PUSHB 32\n    POPA\n    SYSCALL Print.Char\n" +
            "    PUSHLW 0\n    READW\n    POPA\n    SYSCALL Print.Hex\n    POPA\n    SYSCALL Print.Hex\n" +
            "    SYSCALL Print.NewLine\n    DROPW\n    LEAVE\n    HALT\n";
        Assert.Contains("3412 1234\n", RunVm(source));
    }

    [Fact]
    public void VmStringCharacterAndCompare()
    {
        // STRC keeps the VM's PC (the instructions after it run); STRCMP gives -1, 0 or 1
        const string source =
            ".CONST\n    Print.Char 0x24\n    Print.Hex 0x26\n    Print.NewLine 0x28\n" +
            ".DATA\n    HELLO \"HELLO\"\n    ABC \"ABC\"\n    ABD \"ABD\"\n    AB \"AB\"\n" +
            ".MAIN\n" +
            "    PUSHD HELLO\n    PUSHB 1\n    STRC\n    POPA\n    SYSCALL Print.Char\n" +
            "    PUSHD HELLO\n    PUSHB 4\n    STRC\n    POPA\n    SYSCALL Print.Char\n" +
            "    PUSHD ABC\n    PUSHD ABD\n    STRCMP\n    POPA\n    SYSCALL Print.Hex\n" +
            "    PUSHD ABC\n    PUSHD ABC\n    STRCMP\n    POPA\n    SYSCALL Print.Hex\n" +
            "    PUSHD ABD\n    PUSHD ABC\n    STRCMP\n    POPA\n    SYSCALL Print.Hex\n" +
            "    PUSHD AB\n    PUSHD ABC\n    STRCMP\n    POPA\n    SYSCALL Print.Hex\n" +
            "    PUSHD ABC\n    PUSHD AB\n    STRCMP\n    POPA\n    SYSCALL Print.Hex\n" +
            "    SYSCALL Print.NewLine\n    HALT\n";
        Assert.Contains("EOFF0001FF01\n", RunVm(source));
    }

    [Fact]
    public void VmStopsOnAFileThatIsNotAVmProgram()
    {
        var m = With(("bin/vm", "VM/VM.asm"));
        m.Disk.Write("notes.txt", Encoding.ASCII.GetBytes("just some text, not a VM program\n"), false);
        m.Boot();
        string text = Run(m, "vm notes.txt").Replace("\r", "");
        Assert.Equal("Bad Binary\n", text);
        Assert.Contains("memory", Run(m, "mem"));
        m.Disk.Check();
    }

    [Theory]
    [InlineData("hello.c", "", "Hello World!")]
    [InlineData("Fibo.c", "", "Fibo(10) = 55")]
    [InlineData("Loop.c", "", "10000")]
    [InlineData("Args.c", " ONE", "Argument:   ONE")]
    public void CcCompilesSamplesAndTheyRun(string sample, string args, string expected)
    {
        var m = With(("bin/cc", "C/CC.asm"));
        string name = Path.GetFileNameWithoutExtension(sample);
        m.Disk.Write(name + ".c", Sample("C/Samples/" + sample), false);
        m.Boot();
        string compile = Run(m, "cc " + name, 8_000_000_000);
        Assert.True(m.Disk.Files().Any(f => f.Name == name && f.Executable), compile);
        Assert.Contains(expected, Run(m, name + args, 8_000_000_000));
        m.Disk.Check();
    }

    [Fact]
    public void CcIntIsSignedAndPointersAreNot()
    {
        const string source =
            "void main() {\n" +
            "    int i; int x; char* p; char* q;\n" +
            "    x = -49;\n" +
            "    printf(\"%d %d\\n\", x * 229 / 100, x % 3);\n" +
            "    for (i = -2; i <= 1; i++) { printf(\"%d \", i); }\n" +
            "    if (x < 5) { printf(\"lt \"); }\n" +
            "    i = 32767; i++; printf(\"%d\\n\", i);\n" +
            "    p = malloc(30000); q = p + 29000;\n" +
            "    if (p < q) { printf(\"pointers\\n\"); }\n" +
            "}\n";
        var m = With(("bin/cc", "C/CC.asm"));
        m.Disk.Write("signed.c", Encoding.ASCII.GetBytes(source), false);
        m.Boot();
        string compile = Run(m, "cc signed", 8_000_000_000);
        Assert.True(m.Disk.Files().Any(f => f.Name == "signed" && f.Executable), compile);
        string text = Run(m, "signed").Replace("\r", "");
        Assert.Contains("-112 -1\n-2 -1 0 1 lt -32768\npointers\n", text);
        m.Disk.Check();
    }

    [Fact]
    public void CcCompilesTypeAndTheProgramRuns()
    {
        var m = With(("bin/cc", "C/CC.asm"));
        m.Disk.Write("type.c", Sample("C/Tools/Type.c"), false);
        m.Boot();
        string text = Run(m, "cc type.c", 4_000_000_000);
        Assert.True(m.Disk.Files().Any(f => f.Name == "type" && f.Executable), text);
        Assert.Contains("FILE* fp = fopen(arg, \"r\");", Run(m, "type type.c").Replace("\r", ""));
        m.Disk.Check();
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
        m.Disk.Write("hello", new byte[] { (byte)'V', (byte)'M', (byte)'B', 0, 0, 0 }, 0x20);
        m.Boot();
        Assert.Equal("file not found\n", Run(m, "hello"));
    }
}
