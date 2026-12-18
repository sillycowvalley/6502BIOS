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

    [Fact]
    public void VmBranchOnEqualOrUnequalWords()
    {
        // BEQWF and BNEWF on equal words, words whose high bytes differ, and words whose low
        // bytes differ: a letter when the branch is not taken; the D pushed first shows both
        // words are popped either way
        static string Case(string op, string a, string b, string letter, string label) =>
            $"    PUSHW {a}\n    PUSHW {b}\n    {op} {label}\n    PUSHB {letter}\n    POPA\n    SYSCALL Print.Char\n{label}:\n";
        string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n.MAIN\n    PUSHB 68\n" +
            Case("BEQWF", "0x1234", "0x1234", "120", "e1") +
            Case("BEQWF", "0x1234", "0x1334", "65", "e2") +
            Case("BEQWF", "0x1234", "0x1235", "66", "e3") +
            Case("BNEWF", "0x1234", "0x1234", "67", "n1") +
            Case("BNEWF", "0x1234", "0x1334", "120", "n2") +
            Case("BNEWF", "0x1234", "0x1235", "120", "n3") +
            "    POPA\n    SYSCALL Print.Char\n    SYSCALL Print.NewLine\n    HALT\n";
        Assert.Contains("ABCD\n", RunVm(source, "eqw"));
    }

    [Fact]
    public void VmLoopStepsAndTestsInOne()
    {
        // NEXTLW from 0x00FD to 0x0101 (the low byte wraps into the high byte): 5 passes; STEPLL
        // by 16 from 0x00F0 to 0x0120 inclusive (a carry into the high byte): 4 passes
        const string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n.MAIN\n    ENTER 6\n" +
            "    PUSHW 0x00FD\n    POPLW 0\n    PUSHW 0x0101\n    POPLW -2\n" +
            "l1:\n    PUSHB 65\n    POPA\n    SYSCALL Print.Char\n    NEXTLW 0 -2 l1\n" +
            "    PUSHW 0x00F0\n    POPLW 0\n    PUSHW 0x0010\n    POPLW -4\n    PUSHW 0x0120\n    POPLW -2\n" +
            "l2:\n    PUSHB 66\n    POPA\n    SYSCALL Print.Char\n    STEPLL 0 -4 -2 l2\n" +
            "    PUSHB 33\n    POPA\n    SYSCALL Print.Char\n    SYSCALL Print.NewLine\n" +
            "    DROPW\n    DROPW\n    DROPW\n    LEAVE\n    HALT\n";
        Assert.Contains("AAAAABBBB!\n", RunVm(source, "steps"));
    }

    [Fact]
    public void VmStoreAndKeep()
    {
        // STLW stores the word on top in a local and keeps it: the kept word equals the stored
        // one (no x), and the local's low byte is the C stored
        const string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n.MAIN\n    ENTER 2\n" +
            "    PUSHW 0x0043\n    STLW 0\n    PUSHLW 0\n    BEQWF same\n" +
            "    PUSHB 120\n    POPA\n    SYSCALL Print.Char\nsame:\n" +
            "    PUSHLB 0\n    POPA\n    SYSCALL Print.Char\n    SYSCALL Print.NewLine\n" +
            "    DROPW\n    LEAVE\n    HALT\n";
        Assert.Contains("C\n", RunVm(source, "stlw"));
        Assert.DoesNotContain("x", RunVm(source, "stlw"));
    }

    [Fact]
    public void VmPushTwoLocals()
    {
        // PUSH2LW a b pushes a, then b: popped back, b comes first (B), then a (A)
        const string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n.MAIN\n    ENTER 8\n" +
            "    PUSHW 0x0041\n    POPLW 0\n    PUSHW 0x0042\n    POPLW -2\n" +
            "    PUSH2LW 0 -2\n    POPLW -4\n    POPLW -6\n" +
            "    PUSHLB -4\n    POPA\n    SYSCALL Print.Char\n    PUSHLB -6\n    POPA\n    SYSCALL Print.Char\n" +
            "    SYSCALL Print.NewLine\n    DROPW\n    DROPW\n    DROPW\n    DROPW\n    LEAVE\n    HALT\n";
        Assert.Contains("BA\n", RunVm(source, "push2"));
    }

    [Fact]
    public void VmSquare()
    {
        // SQRW: -3 squared is 9, 200 squared is 40000 (over 32767), 257 squared keeps its low 16
        // bits (0x0201), 0 is 0; an x for a wrong one, and the D pushed first shows the stack
        static string Case(string value, string square, string label) =>
            $"    PUSHW {value}\n    SQRW\n    PUSHW {square}\n    BEQWF {label}\n    PUSHB 120\n    POPA\n    SYSCALL Print.Char\n{label}:\n";
        string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n.MAIN\n    PUSHB 68\n" +
            Case("0xFFFD", "9", "s1") + Case("200", "40000", "s2") + Case("257", "0x0201", "s3") + Case("0", "0", "s4") +
            "    POPA\n    SYSCALL Print.Char\n    SYSCALL Print.NewLine\n    HALT\n";
        Assert.Contains("D\n", RunVm(source, "square"));
        Assert.DoesNotContain("x", RunVm(source, "square"));
    }

    [Fact]
    public void VasmSkipsLongCommentsAndBlanksAcrossItsBuffer()
    {
        // vasm reads its source 256 bytes at a time: a comment of 600 characters and a run of
        // 300 blanks (tabs among them) each cross the buffer's end; the code after them counts
        string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n.MAIN\n; " + new string('c', 600) + "\n" +
            string.Concat(Enumerable.Repeat("  \t", 100)) + "PUSHB 65 ; " + new string('d', 300) + "\n" +
            "    POPA\n    SYSCALL Print.Char\n    SYSCALL Print.NewLine\n    HALT\n";
        Assert.Contains("A\n", RunVm(source, "long"));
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

    /// <summary>Samples/Tasks.vma, three tasks at once: pin 0 on and off each half second, every key echoed,
    /// the count printed every 5 seconds; Ctrl+C ends it.</summary>
    [Fact]
    public void VmTasksBlinkEchoAndCount()
    {
        var m = With(("bin/vasm", "VM/vasm.asm"), ("bin/vm", "VM/VM.asm"));
        m.Disk.Write("tasks.vma", Sample("VM/Samples/Tasks.vma"), false);
        m.Boot();
        Assert.Contains("Created", Run(m, "vasm tasks", 4_000_000_000));
        var port = m.Sbc.Via.A;
        var levels = new List<(int Level, long Cycle)>();
        port.Changed += () =>
        {
            int level = (port.Direction & 1) != 0 ? port.Output & 1 : -1;
            if (level >= 0 && (levels.Count == 0 || levels[^1].Level != level)) levels.Add((level, m.Cycles));
        };
        m.Mark();
        m.Type("tasks\r");
        m.WaitFor("\n", 50_000_000);
        m.Run(HopperSbcV2.FastClockHz);                 // a second
        m.Type("ab");
        Assert.Equal("ab\n2 keys\n", m.WaitFor(" keys\n", HopperSbcV2.FastClockHz * 5).Replace("\r", ""));
        Assert.True(levels.Count >= 8, $"{levels.Count} changes of pin 0");
        for (int i = 2; i < 8; i++)
        {
            double seconds = (levels[i].Cycle - levels[i - 1].Cycle) / (double)HopperSbcV2.FastClockHz;
            Assert.InRange(seconds, 0.499, 0.502);
        }
        Assert.Equal(new[] { 0, 1, 0, 1 }, levels.Select(l => l.Level).Take(4).ToArray());
        m.Type("\x03");                                 // Ctrl+C ends it
        m.WaitFor("$ ", 50_000_000);
        m.Disk.Check();
    }

    /// <summary>A switch between two tasks: each of 1000 rounds, task A counts and yields to task B, which yields
    /// back; the cycles against the same rounds with no YIELD give the cost of a switch.</summary>
    [Fact]
    public void VmTaskSwitchCost()
    {
        static string Source(bool yield) =>
            ".CONST\n    GP.N 0x00\n    GP.Done 0x02\n" +
            ".FUNC A\na:\n" + (yield ? "    YIELD\n" : "") + "    PUSHGW GP.N\n    PUSHW1\n    ADDW\n    DUPW\n    POPGW GP.N\n    PUSHW 1000\n    BLEWR a\n" +
            "    PUSHB1\n    POPGB GP.Done\n    STOP\n" +
            ".FUNC B\nb:\n" + (yield ? "    YIELD\n" : "") + "    PUSHGB GP.Done\n    BZR b\n    STOP\n" +
            ".MAIN\n    START A\n    START B\n    STOP\n";
        long Cycles(bool yield)
        {
            var m = With(("bin/vasm", "VM/vasm.asm"), ("bin/vm", "VM/VM.asm"));
            m.Disk.Write("sw.vma", Encoding.ASCII.GetBytes(Source(yield)), false);
            m.Boot();
            Assert.Contains("Created", Run(m, "vasm sw", 4_000_000_000));
            m.Mark();
            m.Type("sw\r");
            m.WaitFor("\n", 50_000_000);
            long start = m.LastMatchCycle;
            m.WaitFor("$ ", 200_000_000);
            return m.LastMatchCycle - start;
        }
        long with = Cycles(true), without = Cycles(false);
        long perSwitch = (with - without) / 2002;
        log.WriteLine($"1000 rounds: {with:N0} cycles with YIELD, {without:N0} without: {perSwitch} cycles a switch");
        Assert.InRange(perSwitch, 100, 180);
    }

    /// <summary>A task that waits with something on the stack is refused: vm says so and ends.</summary>
    [Fact]
    public void VasmCallsAFunctionDeclaredLater()
    {
        // .MAIN first calls One, declared after it; One calls Two, after it too, and Two calls One
        // back (declared before it) until the count is spent: ABABA, then the newline
        const string source =
            ".CONST\n    Print.Char 0x24\n    Print.NewLine 0x28\n    N 0x00\n" +
            ".MAIN\n    PUSHB 5\n    POPGB N\n    CALL One\n    SYSCALL Print.NewLine\n    HALT\n" +
            ".FUNC One\n    PUSHGB N\n    BZF oneEnd\n    PUSHB 'A'\n    POPA\n    SYSCALL Print.Char\n    CALL Two\noneEnd:\n    RET\n" +
            ".FUNC Two\n    PUSHGB N\n    PUSHB1\n    SUBB\n    POPGB N\n    PUSHGB N\n    BZF twoEnd\n    PUSHB 'B'\n    POPA\n    SYSCALL Print.Char\n    PUSHGB N\n    PUSHB1\n    SUBB\n    POPGB N\n    CALL One\ntwoEnd:\n    RET\n";
        Assert.Contains("ABABA\n", RunVm(source));
    }

    [Fact]
    public void VasmReportsACallToNoFunction()
    {
        var m = With(("bin/vasm", "VM/vasm.asm"));
        m.Disk.Write("prog.vma", Encoding.ASCII.GetBytes(".MAIN\n    CALL Nowhere\n    HALT\n.FUNC Somewhere\n    RET\n"), false);
        m.Boot();
        string text = Run(m, "vasm prog", 4_000_000_000).Replace("\r", "");
        Assert.Contains("Unresolved label: Nowhere\n", text);
        Assert.DoesNotContain("Created", text);
    }

    [Fact]
    public void VmTaskWaitingWithTheStackInUseEnds()
    {
        string text = RunVm(".MAIN\n    PUSHW 7\n    YIELD\n    HALT\n");
        Assert.Contains("A task paused with the stack in use\n", text);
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

    [Theory]
    [InlineData("300 7 MULW", "0834")]
    [InlineData("1000 7 DIVW", "008E")]
    [InlineData("1000 7 MODW", "0006")]
    [InlineData("0xFFFF 2 DIVW", "7FFF")]
    [InlineData("0xFFFF 0x8001 MODW", "7FFE")]      // a divisor above 0x8000
    [InlineData("0xFFFF 0xFFFF MULW", "0001")]      // the low 16 bits
    [InlineData("0xFFCF 229 MULI", "D42B")]         // -49 * 229 = -11221
    [InlineData("0xD42B 100 DIVI", "FF90")]         // -11221 / 100 = -112
    [InlineData("0xD42B 100 MODI", "FFEB")]         // -11221 % 100 = -21
    [InlineData("1000 0xFFF9 DIVI", "FF72")]        // 1000 / -7 = -142
    [InlineData("0xFC18 7 MODI", "FFFA")]           // -1000 % 7 = -6
    [InlineData("0xFC18 0xFFF9 DIVI", "008E")]      // -1000 / -7 = 142
    [InlineData("7 0xFFFD MODI", "0001")]           // 7 % -3 = 1
    [InlineData("0x8000 1 DIVI", "8000")]           // -32768 / 1
    [InlineData("0xFFFD 0xFFFB MULI", "000F")]      // -3 * -5 = 15
    [InlineData("0xFFFD 5 MULI", "FFF1")]           // -3 * 5 = -15
    [InlineData("0x8000 2 MULI", "0000")]           // -32768 * 2: the low 16 bits
    [InlineData("0x1234 0x10 DIVW", "0123")]         // a byte divisor
    [InlineData("0x1234 0x10 MODW", "0004")]
    [InlineData("0x00FF 0x10 DIVW", "000F")]         // a byte divisor, a zero high byte
    [InlineData("0xFF38 50 DIVI", "FFFC")]           // -200 / 50 = -4
    [InlineData("0x1234 0 DIVW", "FFFF")]            // by 0
    [InlineData("0x1234 0x0100 DIVW", "0012")]       // the 16-bit path
    [InlineData("0x0034 0 DIVW", "FFFF")]            // by 0, a small dividend
    [InlineData("1000 200 DIVW", "0005")]            // a divisor of 128-255
    [InlineData("1001 200 MODW", "0001")]
    [InlineData("0xFFFF 0x00FF DIVW", "0101")]       // the high byte not under the divisor
    [InlineData("50000 300 DIVW", "00A6")]           // a divisor of 256 or more
    [InlineData("50000 300 MODW", "00C8")]
    [InlineData("200 300 MODW", "00C8")]             // a dividend under 256, a divisor over
    [InlineData("0xFFFF 0xFFFE MODW", "0001")]
    [InlineData("200 200 MULW", "9C40")]             // 8 x 8 bits
    [InlineData("0x0123 0x0045 MULW", "4E6F")]       // 16 x 8
    [InlineData("0xFF9C 0xFF9C MULI", "2710")]       // -100 * -100 = 10000
    [InlineData("0xFC18 0x0100 DIVI", "FFFD")]       // -1000 / 256 = -3
    public void VmMultiplyDivideAndModulo(string operation, string expected)
    {
        // NEXT TOP op: each prints the result MSB then LSB
        string[] parts = operation.Split(' ');
        string source =
            ".CONST\n    Print.Hex 0x26\n    Print.NewLine 0x28\n.MAIN\n" +
            $"    PUSHW {parts[0]}\n    PUSHW {parts[1]}\n    {parts[2]}\n" +
            "    POPA\n    SYSCALL Print.Hex\n    POPA\n    SYSCALL Print.Hex\n    SYSCALL Print.NewLine\n    HALT\n";
        Assert.Contains(expected + "\n", RunVm(source));
    }

    /// <summary>PUSHF pushes the running function's address plus an offset: READB there reads its own code, in
    /// .MAIN and in a function that vm packs after it in the same page.</summary>
    [Fact]
    public void VmPushFunctionAddress()
    {
        const string source =
            ".CONST\n    Print.Hex 0x26\n    Print.NewLine 0x28\n" +
            ".FUNC Second\n    PUSHF 0\n    READB\n    POPA\n    SYSCALL Print.Hex\n    PUSHF 3\n    READB\n    POPA\n    SYSCALL Print.Hex\n    RET\n" +
            ".MAIN\n    PUSHF 0\n    READB\n    POPA\n    SYSCALL Print.Hex\n    CALL Second\n    SYSCALL Print.NewLine\n    HALT\n";
        Assert.Contains("ECEC60\n", RunVm(source));    // PUSHF, PUSHF, POPA
    }

    /// <summary>LTI and LEI compare signed words (NEXT op TOP, a byte 1 or 0); CHARW sign-extends a char.</summary>
    [Fact]
    public void VmSignedComparesAndCharToInt()
    {
        var cases = new (string Next, string Top, string Op, int Expected)[]
        {
            ("0xFFFF", "1", "LTI", 1), ("1", "0xFFFF", "LTI", 0), ("0x8000", "0x7FFF", "LTI", 1),
            ("0x7FFF", "0x8000", "LTI", 0), ("5", "5", "LTI", 0), ("0xFFFE", "0xFFFF", "LTI", 1),
            ("5", "5", "LEI", 1), ("6", "5", "LEI", 0), ("0xFFFE", "0xFFFF", "LEI", 1),
            ("0xFFFF", "0xFFFE", "LEI", 0), ("0x8000", "0x8000", "LEI", 1), ("0x0100", "0xFF00", "LEI", 0),
        };
        var source = new StringBuilder(".CONST\n    Print.Hex 0x26\n    Print.NewLine 0x28\n.MAIN\n");
        foreach (var (next, top, op, _) in cases)
            source.Append($"    PUSHW {next}\n    PUSHW {top}\n    {op}\n    POPA\n    SYSCALL Print.Hex\n");
        foreach (string b in new[] { "0x80", "0x7F", "0xFF", "0" })
            source.Append($"    PUSHB {b}\n    CHARW\n    POPA\n    SYSCALL Print.Hex\n    POPA\n    SYSCALL Print.Hex\n");
        source.Append("    SYSCALL Print.NewLine\n    HALT\n");
        string expected = string.Concat(cases.Select(c => $"{c.Expected:X2}")) + "FF80007FFFFF0000\n";
        Assert.Contains(expected, RunVm(source.ToString()));
    }

    [Theory]
    [InlineData("0xD42B DIVIB 100", "FF90")]         // -11221 / 100 = -112
    [InlineData("1000 DIVIB 7", "008E")]
    [InlineData("0xFF38 DIVIB 200", "FFFF")]         // -200 / 200 = -1
    [InlineData("0xFFCF MULIB 229", "D42B")]         // -49 * 229 = -11221
    [InlineData("300 MULIB 7", "0834")]
    [InlineData("0x1234 MULIB 0", "0000")]
    public void VmMultiplyAndDivideByAByte(string operation, string expected)
    {
        // NEXT op byte: prints the result MSB then LSB
        string[] parts = operation.Split(' ');
        string source =
            ".CONST\n    Print.Hex 0x26\n    Print.NewLine 0x28\n.MAIN\n" +
            $"    PUSHW {parts[0]}\n    {parts[1]} {parts[2]}\n" +
            "    POPA\n    SYSCALL Print.Hex\n    POPA\n    SYSCALL Print.Hex\n    SYSCALL Print.NewLine\n    HALT\n";
        Assert.Contains(expected + "\n", RunVm(source));
    }

    /// <summary>SYSCALL with the Long IDs the BIOS no longer has: vm runs them (System/Long).</summary>
    [Theory]
    [InlineData(123456, -7, "LongMul")]
    [InlineData(-1000000, 3, "LongDiv")]
    [InlineData(-1000000, 3, "LongMod")]
    [InlineData(int.MaxValue, 65536, "LongDiv")]
    [InlineData(7, 0, "LongDiv")]
    [InlineData(7, 0, "LongMod")]
    [InlineData(70000, 70000, "LongMul")]
    [InlineData(-5, 3, "LongAdd")]
    [InlineData(-5, 3, "LongSub")]
    [InlineData(-5, 3, "LongLT")]
    [InlineData(-5, 3, "LongGE")]
    public void VmLongCalls(int a, int b, string call)
    {
        // NEXT = a, TOP = b, the call; prints C, then NEXT in decimal
        static string Words(int v) => $"PUSHW {(uint)v >> 16}\n    POPZW ZP.HI\n    PUSHW {v & 0xFFFF}\n";
        string source =
            ".CONST\n    ZP.NEXT0 0x16\n    ZP.NEXT2 0x18\n    ZP.TOP0 0x12\n    ZP.TOP2 0x14\n" +
            "    Print.Hex 0x26\n    Print.Space 0x2A\n    Print.NewLine 0x28\n    Long.Print 0x3E\n" +
            "    LongAdd 0x34\n    LongSub 0x36\n    LongMul 0x38\n    LongDiv 0x3A\n    LongMod 0x3C\n    LongLT 0x40\n    LongGE 0x4A\n" +
            ".MAIN\n" +
            "    " + Words(a).Replace("ZP.HI", "ZP.NEXT2") + "    POPZW ZP.NEXT0\n" +
            "    " + Words(b).Replace("ZP.HI", "ZP.TOP2") + "    POPZW ZP.TOP0\n" +
            $"    SYSCALL {call}\n    PUSHC\n    POPA\n    SYSCALL Print.Hex\n    SYSCALL Print.Space\n" +
            "    PUSHZQ ZP.NEXT0\n    POPZQ ZP.TOP0\n    SYSCALL Long.Print\n    SYSCALL Print.NewLine\n    HALT\n";
        string expected = call switch
        {
            "LongMul" => "01 " + unchecked(a * b),
            "LongDiv" => b == 0 ? "00 " + a : "01 " + a / b,
            "LongMod" => b == 0 ? "00 " + a : "01 " + a % b,
            "LongAdd" => "01 " + (a + b),
            "LongSub" => "01 " + (a - b),
            "LongLT" => (a < b ? "01 " : "00 ") + a,
            _ => (a >= b ? "01 " : "00 ") + a,
        };
        Assert.Contains(expected + "\n", RunVm(source));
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

    /// <summary>Ctrl+Q F finds a word several lines down and puts the cursor on it: what is typed next lands before the word.</summary>
    [Fact]
    public void EditorFindMovesTheCursorToTheWord()
    {
        var m = With(("edit", "Editor/edit.asm"));
        m.Disk.Write("find.txt", Encoding.ASCII.GetBytes("line one\nline two\nline three\nline four\nthe target is here\nline six\n"), false);
        m.Boot();
        m.Mark();
        m.Type("edit find.txt\r");
        m.Run(70_000_000);
        m.Type("\x11" + "F");                          // Ctrl+Q F
        m.Run(35_000_000);
        m.Type("target\r");
        m.Run(100_000_000);
        m.Type("X");
        m.Run(35_000_000);
        m.Type("\x0B" + "D");
        m.WaitFor("$ ", 1_000_000_000);
        Assert.Equal("line one\nline two\nline three\nline four\nthe Xtarget is here\nline six\n", Encoding.ASCII.GetString(m.Disk.Read("find.txt")));
        m.Disk.Check();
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
