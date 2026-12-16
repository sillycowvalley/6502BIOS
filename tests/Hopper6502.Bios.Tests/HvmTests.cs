using Hopper6502.Hopper;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The Hopper VM (Applets/Hopper/VM): programs assembled by the IDE's <see cref="Hasm"/>, run by vm on the
/// board. Each test is a small program and what it must print.
/// </summary>
public class HvmTests
{
    private readonly ITestOutputHelper log;

    public HvmTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>Assembles the source, puts it and vm on a card, boots and runs it; the output.</summary>
    internal static string Run(ITestOutputHelper log, string source, string command = "prog", long maxCycles = 400_000_000,
        Action<BiosMachine>? setUp = null)
    {
        var result = Hasm.Assemble(source);
        Assert.True(result.Success, string.Join("\n", result.Messages));
        return RunProgram(log, result.Program!, command, maxCycles, setUp);
    }

    /// <summary>Puts the program and hvm on a card, boots and runs it (hvm name); the output.</summary>
    internal static string RunProgram(ITestOutputHelper log, ProgramFile program, string command = "prog", long maxCycles = 400_000_000,
        Action<BiosMachine>? setUp = null)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("bin/hvmf", Builds.Applet("Hopper/VM/hvmf.asm").Image, true);
        m.Disk.Write(command.Split(' ')[0], program.ToBytes(), (byte)0x20);
        m.Boot();
        setUp?.Invoke(m);
        long start = m.Cycles;
        m.Mark();
        m.Type("hvm " + command + "\r");
        m.WaitFor("\n", maxCycles);                        // the echoed line
        string text = m.WaitFor(m.Prompt, maxCycles).Replace("\r", "");
        text = text[..text.LastIndexOf("/ " + m.Prompt)];   // the prompt (at the root) may follow the output on its line
        log.WriteLine($"$ {command}\n{text}{m.Cycles - start:N0} cycles");
        return text;
    }

    private string Run(string source, string command = "prog") => Run(log, source, command);

    /// <summary>What the program printed.</summary>
    private string Output(string source, string command = "prog") => Run(source, command);

    private const string Main = ".MAIN\n    ENTER 0\n";
    private const string End = "    RET 0\n";

    // writes the top int and a space
    private const string Int = "    SYS 3\n    PUSHIB 32\n    SYS 0\n";
    private const string UInt = "    SYS 4\n    PUSHIB 32\n    SYS 0\n";

    [Fact]
    public void HelloWorld()
    {
        Assert.Equal("Hello, World!\n", Output("""
            .DATA
                HELLO "Hello, World!"
            .MAIN
                ENTER 0
                PUSHC HELLO
                SYS 1
                SYS 2
                RET 0
            """));
    }

    [Fact]
    public void IntegerArithmetic()
    {
        string source = Main
            + "    PUSHI 1000\n    PUSHI 234\n    ADD\n" + Int
            + "    PUSHI 5\n    PUSHI 12\n    SUB\n" + Int
            + "    PUSHI -123\n    PUSHI 45\n    MUL\n" + Int
            + "    PUSHI -7\n    PUSHI 2\n    DIV\n" + Int
            + "    PUSHI -7\n    PUSHI 2\n    MOD\n" + Int
            + "    PUSHI 7\n    PUSHI -2\n    DIV\n" + Int
            + "    PUSHI 30000\n    PUSHI 7\n    DIV\n" + Int
            + "    PUSHI 60000\n    PUSHI 300\n    DIVU\n" + UInt
            + "    PUSHI 60000\n    PUSHI 7\n    MODU\n" + UInt
            + "    PUSHI 255\n    PUSHI 257\n    MULU\n" + UInt
            + "    PUSHI 77\n    NEG\n" + Int
            + "    PUSHI 0x0F0F\n    PUSHI 0x00FF\n    AND\n" + UInt
            + "    PUSHI 0x0F00\n    PUSHI 0x00F0\n    OR\n" + UInt
            + "    PUSHI 0x0FF0\n    PUSHI 0x00FF\n    XOR\n" + UInt
            + "    PUSHI 0\n    COM\n" + UInt
            + "    PUSHI 3\n    PUSHIB 4\n    SHL\n" + UInt
            + "    PUSHI -16\n    PUSHIB 2\n    SHR\n" + UInt
            + "    PUSHI 100\n    ADDI 200\n" + Int
            + "    PUSHI1\n    NOT\n" + Int
            + "    PUSHIM1\n" + Int
            + "    PUSHI 9\n    PUSHI 4\n    SWAP\n    SUB\n" + Int
            + "    PUSHI 6\n    DUP\n    MUL\n" + Int
            + "    PUSHI 1\n    PUSHI 2\n    DROP\n" + Int
            + End;
        Assert.Equal("1234 -7 -5535 -3 -1 -3 4285 200 3 65535 -77 15 4080 3855 65535 48 16380 300 0 -1 -5 36 1 ",
            Output(source));
    }

    /// <summary>DIV, MOD, DIVU and MODU against C#'s, divisors on either side of 128 and 256 (IntMath.Divide's paths).</summary>
    [Fact]
    public void DivisionMatchesCSharp()
    {
        int[] unsignedN = { 0, 1, 7, 49, 50, 99, 100, 127, 128, 200, 255, 256, 257, 1000, 4999, 12345, 32767, 32768, 40000, 65535 };
        int[] unsignedD = { 1, 2, 3, 7, 10, 50, 100, 127, 128, 129, 200, 255, 256, 300, 1000, 32767 };
        int[] signedN = { 0, 1, -1, 7, -7, 50, -50, 127, -128, 255, -256, 1000, -1000, 32767, -32768, 12345, -12345 };
        int[] signedD = { 2, -2, 7, -7, 50, -50, 127, -127, 128, -128, 129, 300, -300, 32767 };
        var source = new System.Text.StringBuilder(Main);
        var expected = new System.Text.StringBuilder();
        foreach (int n in unsignedN)
            foreach (int d in unsignedD)
            {
                source.Append($"    PUSHI {n}\n    PUSHI {d}\n    DIVU\n{UInt}    PUSHI {n}\n    PUSHI {d}\n    MODU\n{UInt}");
                expected.Append($"{n / d} {n % d} ");
            }
        foreach (int n in signedN)
            foreach (int d in signedD)
            {
                source.Append($"    PUSHI {n}\n    PUSHI {d}\n    DIV\n{Int}    PUSHI {n}\n    PUSHI {d}\n    MOD\n{Int}");
                expected.Append($"{n / d} {n % d} ");
            }
        source.Append(End);
        Assert.Equal(expected.ToString(), Output(source.ToString()));
    }

    [Theory]
    [InlineData("PUSHI 32767\n    PUSHI1\n    ADD", "0D")]
    [InlineData("PUSHI -32768\n    PUSHI1\n    SUB", "0D")]
    [InlineData("PUSHI 65535\n    PUSHI1\n    ADDU", "0D")]
    [InlineData("PUSHI0\n    PUSHI1\n    SUBU", "0D")]
    [InlineData("PUSHI 300\n    PUSHI 300\n    MUL", "0D")]
    [InlineData("PUSHI -200\n    PUSHI 200\n    MUL", "0D")]
    [InlineData("PUSHI 256\n    PUSHI 256\n    MULU", "0D")]
    [InlineData("PUSHI -32768\n    NEG", "0D")]
    [InlineData("PUSHI -32768\n    PUSHIM1\n    DIV", "0D")]
    [InlineData("PUSHI 5\n    PUSHI0\n    DIV", "04")]
    [InlineData("PUSHI 5\n    PUSHI0\n    MODU", "04")]
    [InlineData("PUSHI 256\n    CHKB", "0D")]
    [InlineData("PUSHIM1\n    CHK15", "08")]
    [InlineData("PUSHI 256\n    CNVB", "08")]
    [InlineData("PUSHI1\n    PUSHIB 16\n    SHL", "0D")]
    [InlineData("PUSHI 32767\n    ADDI 1", "0D")]
    [InlineData("PUSHI 65535\n    ADDUI 1", "0D")]
    [InlineData("PUSHIB 3\n    SYS 20", "03")]
    [InlineData("SYS 99", "0A")]
    public void FaultsStopTheProgram(string code, string fault)
    {
        string text = Output(Main + "    " + code + "\n    SYS 3\n" + End);
        Assert.StartsWith("\nfault 0x" + fault + " at 0x", text);
    }

    /// <summary>MULLL, DIVLL and DIVIB as PUSHL2 or PUSHIB and MUL or DIV; INCJLELI as INCL then JLELI.</summary>
    [Fact]
    public void FusedArithmeticMatchesCSharp()
    {
        var pairs = new[] { (7, 3), (-7, 3), (7, -3), (-7, -3), (180, 180), (-181, 181), (32767, 1), (323, 100), (-32768, 1), (0, 9) };
        var source = new System.Text.StringBuilder(".MAIN\n    ENTER 2\n");
        var expected = new System.Text.StringBuilder();
        foreach (var (a, b) in pairs)
        {
            source.Append($"    PUSHI {a}\n    STL 0\n    PUSHI {b}\n    STL 1\n    MULLL 0 1\n{Int}    DIVLL 0 1\n{Int}");
            expected.Append($"{a * b} {a / b} ");
            if (b is > 0 and < 256)
            {
                source.Append($"    PUSHL 0\n    DIVIB {b}\n{Int}");
                expected.Append($"{a / b} ");
            }
        }
        // 32760 to 32766 by INCJLELI: seven passes
        source.Append("    PUSHI 32760\n    STL 0\nL1:\n    PUSHL 0\n" + Int + "    INCJLELI 0 32766 L1\n    PUSHL 0\n" + Int);
        for (int i = 32760; i <= 32767; i++) expected.Append($"{i} ");
        source.Append("    RET 2\n");
        Assert.Equal(expected.ToString(), Output(source.ToString()));
    }

    [Theory]
    [InlineData("PUSHI 32767\n    STL 0\n    INCJLELI 0 32767 L1\nL1:\n    PUSHL 0", "0D")]
    [InlineData("PUSHI 300\n    STL 0\n    PUSHI 300\n    STL 1\n    MULLL 0 1", "0D")]
    [InlineData("PUSHI 5\n    STL 0\n    PUSHI0\n    STL 1\n    DIVLL 0 1", "04")]
    public void FusedFaults(string code, string fault)
    {
        string text = Output(".MAIN\n    ENTER 2\n    " + code + "\n    SYS 3\n    RET 2\n");
        Assert.StartsWith("\nfault 0x" + fault + " at 0x", text);
    }

    [Fact]
    public void TheMostNegativeNumbers()
    {
        Assert.Equal("-32768 -32768 32767 ", Output(Main
            + "    PUSHI -128\n    PUSHI 256\n    MUL\n" + Int
            + "    PUSHI -32768\n    PUSHI1\n    DIV\n" + Int
            + "    PUSHI -32767\n    PUSHIM1\n    MUL\n" + Int
            + End));
    }

    [Fact]
    public void Comparisons()
    {
        var pairs = new[] { (-5, 3), (3, -5), (7, 7), (-32768, 32767), (0, -1) };
        var ops = new[] { "EQ", "NE", "LT", "LE", "GT", "GE", "LTU", "LEU", "GTU", "GEU" };
        string source = Main;
        string expected = "";
        foreach (var (a, b) in pairs)
            foreach (string op in ops)
            {
                source += $"    PUSHI {a}\n    PUSHI {b}\n    {op}\n    SYS 3\n";
                uint ua = (ushort)a, ub = (ushort)b;
                bool r = op switch
                {
                    "EQ" => a == b, "NE" => a != b, "LT" => a < b, "LE" => a <= b, "GT" => a > b, "GE" => a >= b,
                    "LTU" => ua < ub, "LEU" => ua <= ub, "GTU" => ua > ub, _ => ua >= ub,
                };
                expected += r ? "1" : "0";
            }
        Assert.Equal(expected, Output(source + End));
    }

    [Fact]
    public void CompareAndJump()
    {
        // each pair and each fused jump: 1 when it jumps
        var pairs = new[] { (-5, 3), (3, -5), (7, 7), (-32768, 32767), (0, -1) };
        var ops = new[] { "JEQ", "JNE", "JLT", "JLE", "JGT", "JGE", "JLTU", "JLEU", "JGTU", "JGEU" };
        string source = Main;
        string expected = "";
        int n = 0;
        foreach (var (a, b) in pairs)
            foreach (string op in ops)
            {
                source += $"    PUSHI {a}\n    PUSHI {b}\n    {op} yes{n}\n    PUSHI0\n    JMPB done{n}\nyes{n}:\n    PUSHI1\ndone{n}:\n    SYS 3\n";
                n++;
                uint ua = (ushort)a, ub = (ushort)b;
                bool r = op switch
                {
                    "JEQ" => a == b, "JNE" => a != b, "JLT" => a < b, "JLE" => a <= b, "JGT" => a > b, "JGE" => a >= b,
                    "JLTU" => ua < ub, "JLEU" => ua <= ub, "JGTU" => ua > ub, _ => ua >= ub,
                };
                expected += r ? "1" : "0";
            }
        Assert.Equal(expected, Output(source + End));
    }

    [Fact]
    public void LocalAgainstAConstant()
    {
        // each pair and each JxxLI (local 0 against the constant): 1 when it jumps
        var pairs = new[] { (-5, 3), (3, -5), (7, 7), (-32768, 32767), (0, -1), (300, 300), (256, 255) };
        var ops = new[] { "JEQLI", "JNELI", "JLTLI", "JLELI", "JGTLI", "JGELI", "JLTULI", "JLEULI", "JGTULI", "JGEULI" };
        string source = ".MAIN\n    ENTER 1\n";
        string expected = "";
        int n = 0;
        foreach (var (a, b) in pairs)
            foreach (string op in ops)
            {
                source += $"    PUSHI {a}\n    STL 0\n    {op} 0, {b}, yes{n}\n    PUSHI0\n    JMPB done{n}\nyes{n}:\n    PUSHI1\ndone{n}:\n    SYS 3\n";
                n++;
                uint ua = (ushort)a, ub = (ushort)b;
                bool r = op switch
                {
                    "JEQLI" => a == b, "JNELI" => a != b, "JLTLI" => a < b, "JLELI" => a <= b, "JGTLI" => a > b, "JGELI" => a >= b,
                    "JLTULI" => ua < ub, "JLEULI" => ua <= ub, "JGTULI" => ua > ub, _ => ua >= ub,
                };
                expected += r ? "1" : "0";
            }
        Assert.Equal(expected, Output(source + "    RET 1\n"));
    }

    [Fact]
    public void FusedLocalForms()
    {
        // locals 0 = 1000, 1 = 234: ADDLL, PUSHL2 (twice), SUBI, SUBUI, PADDI, PADDUI, PSUBI, PSUBUI
        string space = "    PUSHIB 32\n    SYS 0\n";
        Assert.Equal("1234 1234 234 1224 990 489 1489 224 234 ", Output(
            ".MAIN\n    ENTER 2\n    PUSHI 1000\n    STL 0\n    PUSHIB 234\n    STL 1\n"
            + "    ADDLL 0 1\n    PUSHL 0\n    SYS 3\n" + space
            + "    PUSHL2 0 1\n    DROP\n    SYS 3\n" + space
            + "    PUSHL2 0 1\n    SYS 3\n" + space + "    DROP\n"
            + "    PUSHL 0\n    SUBI 10\n    SYS 3\n" + space
            + "    PUSHI 1000\n    SUBUI 10\n    SYS 4\n" + space
            + "    PADDI 1 255\n    SYS 3\n" + space
            + "    PADDUI 0 255\n    SYS 4\n" + space
            + "    PSUBI 1 10\n    SYS 3\n" + space
            + "    PSUBUI 1 0\n    SYS 4\n" + space
            + "    RET 2\n"));
    }

    [Theory]
    [InlineData("PUSHI 32767\n    STL 0\n    PUSHI1\n    STL 1\n    ADDLL 0 1", "0D")]
    [InlineData("PUSHI 65535\n    STL 0\n    PUSHI1\n    STL 1\n    ADDULL 0 1", "0D")]
    [InlineData("PUSHI 32767\n    STL 0\n    PADDI 0 1", "0D")]
    [InlineData("PSUBUI 0 1", "0D")]
    [InlineData("PUSHI -32768\n    SUBI 1", "0D")]
    [InlineData("PUSHIB 3\n    ANEW 2\n    STLR 0\n    PUSHIB 3\n    STL 1\n    AGETLL 0 1", "02")]
    [InlineData("PUSHIB 3\n    ANEW 2\n    STLR 0\n    PUSHIM1\n    STL 1\n    PUSHI1\n    ASETLL 0 1", "02")]
    public void FusedFormsFault(string code, string fault)
    {
        Assert.StartsWith($"fault 0x{fault} at 0x", Output(".MAIN\n    ENTER 2\n    " + code + "\n    RET 2\n").TrimStart());
    }

    [Fact]
    public void ElementsByALocalIndex()
    {
        // a global array and a local one, read and written by a local index (2); a write to an
        // array something else holds copies it first, and the other holder keeps the old elements
        string space = "    PUSHIB 32\n    SYS 0\n";
        Assert.Equal("7 9 5 7 1 9 ", Output(
            ".GLOBALS\n    word G\n.MAIN\n    ENTER 3\n"
            + "    PUSHIB 4\n    ANEW 2\n    STGR G\n"
            + "    PUSHIB 4\n    ANEW 1\n    STLR 0\n"
            + "    PUSHIB 2\n    STL 1\n"
            + "    PUSHIB 7\n    ASETGL G 1\n    AGETGL G 1\n    SYS 3\n" + space
            + "    PUSHIB 9\n    ASETLL 0 1\n    AGETLL 0 1\n    SYS 3\n" + space
            + "    PUSHGR G\n    STLR 2\n"                      // local 2 holds G's array too
            + "    PUSHIB 5\n    ASETGL G 1\n    AGETGL G 1\n    SYS 3\n" + space
            + "    AGETLL 2 1\n    SYS 3\n" + space            // the old array keeps 7
            + "    PUSHLR 0\n    STLR 2\n"                      // local 2 holds local 0's array
            + "    PUSHIB 1\n    ASETLL 0 1\n    AGETLL 0 1\n    SYS 3\n" + space
            + "    AGETLL 2 1\n    SYS 3\n" + space            // the old array keeps 9
            + "    RELL 0\n    RELL 2\n    RET 3\n"));
    }

    /// <summary>ASETGLB: a byte into a global array's element at a local index, words too, copied on write.</summary>
    [Fact]
    public void AConstantIntoAGlobalArray()
    {
        string space = "    PUSHIB 32\n    SYS 0\n";
        Assert.Equal("200 0 255 7 ", Output(
            ".GLOBALS\n    word G\n    word B\n.MAIN\n    ENTER 3\n"
            + "    PUSHIB 4\n    ANEW 2\n    STGR G\n"
            + "    PUSHIB 4\n    ANEW 1\n    STGR B\n"
            + "    PUSHIB 2\n    STL 1\n"
            + "    PUSHI -1\n    ASETGL G 1\n    ASETGLB G 1 200\n    AGETGL G 1\n    SYS 3\n" + space
            + "    ASETGLB B 1 0\n    AGETGL B 1\n    SYS 3\n" + space
            + "    PUSHIB 7\n    ASETGL B 1\n"
            + "    PUSHGR B\n    STLR 2\n"                      // local 2 holds B's array too
            + "    ASETGLB B 1 255\n    AGETGL B 1\n    SYS 3\n" + space
            + "    AGETLL 2 1\n    SYS 3\n" + space            // the old array keeps 7
            + "    RELL 2\n    RET 3\n"));
    }

    [Fact]
    public void ExtendedInstructions()
    {
        // behind EXT: long arithmetic and compares, the widenings, memory (a byte of the services' scratch)
        string space = "    PUSHIB 32\n    SYS 0\n";
        Assert.Equal("100000 -5 1 171 ", Output(
            ".MAIN\n    ENTER 0\n"
            + "    PUSHI1\n    PUSHI 34464\n    PUSHI0\n    PUSHI0\n    ADDL\n    SYS 5\n" + space
            + "    PUSHI -5\n    WIDEN\n    SYS 5\n" + space
            + "    PUSHIB 3\n    WIDENU\n    PUSHI0\n    PUSHIB 3\n    EQL\n    SYS 3\n" + space
            + "    PUSHIB 0x7E\n    PUSHIB 171\n    WRITEB\n    PUSHIB 0x7E\n    READB\n    SYS 4\n" + space
            + "    RET 0\n"));
    }

    [Fact]
    public void RecordsHoldTheirMembers()
    {
        // a record of a word, a long and a string: set, read, copied on a write through a second
        // holder, and every block back on the heap after
        string space = "    PUSHIB 32\n    SYS 0\n";
        string text = Output(
            ".DATA\n    byte DESC 4, 0, 1, 2, 3\n    S \"hi\"\n.MAIN\n    ENTER 2\n"
            + "    SYS 22\n    SYS 4\n" + space
            + "    RNEW DESC\n    STLR 0\n"
            + "    PUSHIB 7\n    RSETL 0 0\n"
            + "    PUSHI1\n    PUSHI 34464\n    RSETL 0 1\n"
            + "    PUSHC S\n    RSETL 0 3\n"
            + "    PUSHLR 0\n    RGET 0\n    SYS 3\n" + space
            + "    PUSHLR 0\n    RGET 1\n    SYS 5\n" + space
            + "    PUSHLR 0\n    RGET 3\n    SYS 1\n" + space
            + "    PUSHLR 0\n    STLR 1\n"
            + "    PUSHIB 9\n    RSETL 1 0\n"
            + "    PUSHLR 0\n    RGET 0\n    SYS 3\n" + space
            + "    PUSHLR 1\n    RGET 0\n    SYS 3\n" + space
            + "    PUSHLR 1\n    RGET 3\n    SYS 1\n" + space
            + "    RELL 0\n    RELL 1\n"
            + "    SYS 22\n    SYS 4\n"
            + "    RET 2\n");
        var parts = text.Split(' ');
        Assert.Equal("7 100000 hi 7 9 hi", string.Join(" ", parts[1..7]));
        Assert.Equal(parts[0], parts[7]);
    }

    [Fact]
    public void ListsGrowAndShrink()
    {
        // a list of words: 10 appended (it grows past 4 and 8), one set, one put in at 0, one taken
        // out; a list of strings shared and changed (copied first); every block back after
        string space = "    PUSHIB 32\n    SYS 0\n";
        string loop = "";
        for (int i = 0; i < 10; i++) loop += $"    PUSHLA 0\n    PUSHIB {i * 3}\n    LAPP 1\n";
        string text = Output(
            ".DATA\n    A \"a\"\n    B \"b\"\n.MAIN\n    ENTER 3\n"
            + "    SYS 22\n    SYS 4\n" + space
            + "    LNEW 1\n    STLR 0\n" + loop
            + "    PUSHLR 0\n    ACNT\n    SYS 4\n" + space
            + "    PUSHLA 0\n    PUSHIB 4\n    PUSHI 1000\n    LSET 1\n"
            + "    PUSHLA 0\n    PUSHI0\n    PUSHIB 99\n    LINS 1\n"
            + "    PUSHLA 0\n    PUSHIB 2\n    LREM 1\n"
            + "    PUSHLR 0\n    PUSHI0\n    LGET 1\n    SYS 4\n" + space
            + "    PUSHLR 0\n    PUSHIB 4\n    LGET 1\n    SYS 4\n" + space
            + "    PUSHLR 0\n    PUSHIB 9\n    LGET 1\n    SYS 4\n" + space
            + "    PUSHLR 0\n    ACNT\n    SYS 4\n" + space
            + "    LNEW 3\n    STLR 1\n"
            + "    PUSHLA 1\n    PUSHC A\n    LAPP 3\n"
            + "    PUSHLA 1\n    PUSHC B\n    LAPP 3\n"
            + "    PUSHLR 1\n    STLR 2\n"
            + "    PUSHLA 2\n    PUSHI0\n    PUSHC B\n    LSET 3\n"
            + "    PUSHLR 1\n    PUSHI0\n    LGET 3\n    SYS 1\n"
            + "    PUSHLR 2\n    PUSHI0\n    LGET 3\n    SYS 1\n" + space
            + "    PUSHLA 1\n    LCLR 3\n"
            + "    PUSHLR 1\n    ACNT\n    SYS 4\n" + space
            + "    RELL 0\n    RELL 1\n    RELL 2\n"
            + "    SYS 22\n    SYS 4\n"
            + "    RET 3\n");
        var parts = text.Split(' ');
        Assert.Equal("10 99 1000 27 10 ab 0", string.Join(" ", parts[1..8]));
        Assert.Equal(parts[0], parts[8]);
    }

    [Theory]
    [InlineData("LNEW 1\n    STLR 0\n    PUSHLR 0\n    PUSHI0\n    LGET 1", "01")]
    [InlineData("LNEW 1\n    STLR 0\n    PUSHLA 0\n    PUSHI1\n    PUSHI1\n    LINS 1", "01")]
    [InlineData("LNEW 1\n    STLR 0\n    PUSHLA 0\n    PUSHI0\n    LREM 1", "01")]
    public void ListIndexFaults(string code, string fault)
    {
        Assert.StartsWith($"fault 0x{fault} at 0x", Output(".MAIN\n    ENTER 2\n    " + code + "\n    RET 2\n").TrimStart());
    }

    [Fact]
    public void JumpsLoopsAndCalls()
    {
        // a loop to 5 (short jumps), a long forward jump, and calls with results of one and two values
        string padding = string.Concat(Enumerable.Repeat("    NOT\n", 140));
        Assert.Equal("01234 far 42 7 100000 1 ", Output("""
            .DATA
                FAR "far "
            .FUNC Answer          ; Answer(a, b) = a * b
                ENTER 0
                PUSHL 1
                PUSHL 0
                MUL
                RET1 2
            .FUNC Wide            ; a long: 100000
                ENTER 0
                PUSHI 1
                PUSHI 34464
                RET2 0
            .MAIN
                ENTER 1
            again:
                PUSHL 0
                SYS 3
                INCL 0
                PUSHL 0
                PUSHIB 5
                LT
                JNZB again
                PUSHIB 32
                SYS 0
                PUSHI1
                JNZ far
                PUSHI1
            """ + "\n" + padding + """
            far:
                PUSHC FAR
                SYS 1
                PUSHIB 6
                PUSHIB 7
                CALL Answer
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHI1
                JZ notTaken
                PUSHIB 7
                SYS 3
                PUSHIB 32
                SYS 0
            notTaken:
                CALL Wide
                SYS 5
                PUSHIB 32
                SYS 0
                PUSHI0
                JZB taken
                PUSHIB 9
                SYS 3
            taken:
                PUSHI1
                SYS 3
                PUSHIB 32
                SYS 0
                RET 1
            """));
    }

    [Fact]
    public void Locals()
    {
        Assert.Equal("5 3 -1 65535 70000 70000 ", Output(Main.Replace("ENTER 0", "ENTER 4")
            + "    PUSHIB 5\n    STL 0\n    PUSHL 0\n" + Int
            + "    PUSHIB 2\n    STL 1\n    DECL 0\n    DECL 0\n    PUSHL 0\n" + Int
            + "    PUSHI0\n    STL 1\n    DECL 1\n    PUSHL 1\n" + Int
            + "    PUSHI 65534\n    STL 1\n    INCLU 1\n    PUSHL 1\n" + UInt
            + "    PUSHI 1\n    PUSHI 4464\n    STLL 2\n    PUSHLL 2\n    SYS 5\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHLL 2\n    SYS 8\n    SYS 1\n    PUSHIB 32\n    SYS 0\n"
            + End));
    }

    [Fact]
    public void Globals()
    {
        Assert.Equal("11 -2147483648 ", Output("""
            .GLOBALS
                word A
                long L
                word B
            .MAIN
                ENTER 0
                PUSHIB 4
                STG A
                PUSHIB 7
                STG B
                PUSHG A
                PUSHG B
                ADD
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHI 0x8000
                PUSHI0
                STGL L
                PUSHGL L
                SYS 5
                PUSHIB 32
                SYS 0
                RET 0
            """));
    }

    [Fact]
    public void Longs()
    {
        // (100000 * 3 - 1) / 7 = 42857, % 7 = 0; 2147483647 + 1 faults
        Assert.Equal("42857 1 -42857 1 1 0 1 0 1 -5 65535 300 ", Output(Main
            + "    PUSHI 1\n    PUSHI 34464\n    PUSHI0\n    PUSHIB 3\n    MULL\n    PUSHIM1\n    WIDEN\n    ADDL\n    PUSHI0\n    PUSHIB 7\n    DIVL\n    SYS 5\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHI 4\n    PUSHI 37856\n    PUSHI0\n    PUSHIB 7\n    MODL\n    SYS 5\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHI0\n    PUSHI 42857\n    NEGL\n    SYS 5\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHIM1\n    PUSHIM1\n    PUSHI0\n    PUSHI1\n    LTL\n    SYS 3\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHI0\n    PUSHI1\n    PUSHI0\n    PUSHI1\n    EQL\n    SYS 3\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHI0\n    PUSHI1\n    PUSHI0\n    PUSHI1\n    NEL\n    SYS 3\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHI1\n    PUSHI0\n    PUSHI0\n    PUSHIM1\n    GTL\n    SYS 3\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHI1\n    PUSHI0\n    PUSHI0\n    PUSHIM1\n    LEL\n    SYS 3\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHI1\n    PUSHI0\n    PUSHI1\n    PUSHI0\n    GEL\n    SYS 3\n    PUSHIB 32\n    SYS 0\n"
            + "    PUSHI -5\n    WIDEN\n    NARROWI\n" + Int
            + "    PUSHIM1\n    WIDENU\n    NARROWU\n" + UInt
            + "    PUSHI 300\n    WIDEN\n    NARROWI\n" + Int
            + End));
    }

    [Theory]
    [InlineData("PUSHI 0x7FFF\n    PUSHIM1\n    PUSHI0\n    PUSHI1\n    ADDL")]
    [InlineData("PUSHI 0x8000\n    PUSHI0\n    PUSHI0\n    PUSHI1\n    SUBL")]
    [InlineData("PUSHI 0x8000\n    PUSHI0\n    NEGL")]
    [InlineData("PUSHI1\n    PUSHI0\n    NARROWI")]
    [InlineData("PUSHI0\n    PUSHI 0x8000\n    NARROWI")]
    [InlineData("PUSHIM1\n    PUSHIM1\n    NARROWU")]
    public void LongFaults(string code)
    {
        Assert.StartsWith("\nfault 0x0D", Output(Main + "    " + code + "\n" + End));
    }

    [Fact]
    public void LongDivisionByZero()
    {
        Assert.StartsWith("\nfault 0x04", Output(Main + "    PUSHI0\n    PUSHI1\n    PUSHI0\n    PUSHI0\n    DIVL\n" + End));
    }

    [Fact]
    public void Strings()
    {
        // "ab" + "cde", its length, a character, + a char, equality, and the decimal texts
        Assert.Equal("abcde 5 99 abcdeZ 1 0 -32768 65535 -2147483648 ", Output("""
            .DATA
                AB "ab"
                CDE "cde"
                ABCDE "abcde"
            .MAIN
                ENTER 1
                PUSHC AB
                PUSHC CDE
                SCAT
                STLR 0
                PUSHLR 0
                SYS 1
                PUSHIB 32
                SYS 0
                PUSHLR 0
                SLEN
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHLR 0
                PUSHIB 2
                SGET
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHLR 0
                PUSHIB 'Z'
                SCATC
                SYS 1
                PUSHIB 32
                SYS 0
                PUSHLR 0
                PUSHC ABCDE
                SEQ
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHC AB
                PUSHC ABCDE
                SEQ
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHI -32768
                SYS 6
                SYS 1
                PUSHIB 32
                SYS 0
                PUSHIM1
                SYS 7
                SYS 1
                PUSHIB 32
                SYS 0
                PUSHI 0x8000
                PUSHI0
                SYS 8
                SYS 1
                PUSHIB 32
                SYS 0
                RELL 0
                RET 1
            """));
    }

    [Fact]
    public void AStringIndexOutOfRangeFaults()
    {
        Assert.StartsWith("\nfault 0x05", Output(".DATA\n    AB \"ab\"\n" + Main + "    PUSHC AB\n    PUSHIB 2\n    SGET\n" + End));
    }

    [Fact]
    public void ObjectsGoBackToTheHeap()
    {
        // a thousand concatenations, each released: the free memory is as it was
        string text = Output("""
            .DATA
                AB "ab"
            .MAIN
                ENTER 2
                SYS 22
                STL 1
                PUSHI 1000
                STL 0
            again:
                PUSHC AB
                PUSHC AB
                SCAT
                PUSHIB 'c'
                SCATC
                DROPR
                PUSHIB 7
                ANEW 2
                STLR 2
                DECL 0
                PUSHL 0
                JNZB again
                RELL 2
                SYS 22
                PUSHL 1
                SUBU
                SYS 3
                RET 2
            """.Replace("ENTER 2", "ENTER 3").Replace("RET 2", "RET 3"));
        Assert.Equal("0", text);
    }

    [Fact]
    public void Arrays()
    {
        // word and byte arrays in locals and globals, their counts, and an array copied when it
        // changes while another variable holds it
        Assert.Equal("1000 -2 200 0 3 7 9 7 ", Output("""
            .GLOBALS
                word G
            .MAIN
                ENTER 2
                PUSHIB 3
                ANEW 2
                STLR 0
                PUSHIB 1
                PUSHI 1000
                ASETL 0
                PUSHIB 2
                PUSHI -2
                ASETL 0
                PUSHIB 1
                AGETL 0
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHIB 2
                AGETL 0
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHIB 5
                ANEW 1
                STGR G
                PUSHIB 4
                PUSHIB 200
                ASETG G
                PUSHIB 4
                AGETG G
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHIB 3
                AGETG G
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHLR 0
                ACNT
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHIB 0
                PUSHIB 7
                ASETL 0
                PUSHLR 0
                STLR 1
                PUSHIB 0
                PUSHIB 9
                ASETL 1
                PUSHIB 0
                AGETL 0
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHIB 0
                AGETL 1
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHIB 0
                AGETL 0
                SYS 3
                PUSHIB 32
                SYS 0
                RELL 0
                RELL 1
                RET 2
            """));
    }

    [Theory]
    [InlineData("PUSHIB 3\n    AGETL 0")]
    [InlineData("PUSHIM1\n    AGETL 0")]
    [InlineData("PUSHIB 3\n    PUSHI1\n    ASETL 0")]
    public void AnArrayIndexOutOfRangeFaults(string code)
    {
        Assert.StartsWith("\nfault 0x02", Output(".MAIN\n    ENTER 1\n    PUSHIB 3\n    ANEW 1\n    STLR 0\n    " + code + "\n    RET 1\n"));
    }

    [Fact]
    public void RefArguments()
    {
        // Swap(ref a, ref b) on two locals and on a global
        Assert.Equal("2 1 5 4 ", Output("""
            .GLOBALS
                word G
            .FUNC Swap
                ENTER 1
                PUSHRL 2
                STL 0
                PUSHRL 1
                STRL 2
                PUSHL 0
                STRL 1
                RET 3
            .MAIN
                ENTER 2
                PUSHIB 1
                STL 0
                PUSHIB 2
                STL 1
                PUSHLA 0
                PUSHLA 1
                CALL Swap
                PUSHL 0
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHL 1
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHIB 4
                STG G
                PUSHIB 5
                STL 0
                PUSHA G
                PUSHLA 0
                CALL Swap
                PUSHG G
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHL 0
                SYS 3
                PUSHIB 32
                SYS 0
                RET 2
            """));
    }

    [Fact]
    public void MemoryZeroPageAndTheBios()
    {
        // WRITEB/READB, WRITEW/READW on a global; PUSHZP/STZP; PrintChar (0x24) through BIOS
        Assert.Equal("171 4660 4660 QQQ81 ", Output("""
            .GLOBALS
                word W
            .MAIN
                ENTER 0
                PUSHA W
                PUSHIB 0xAB
                WRITEB
                PUSHA W
                READB
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHA W
                PUSHI 0x1234
                WRITEW
                PUSHA W
                READW
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHI 0x1234
                STZP 0x90
                PUSHZP 0x90
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHIB 'Q'
                BIOS 0x24
                DROP
                SYS 0
                PUSHIB 'Q'
                BIOS 0x24
                DROP
                SYS 3
                PUSHIB 32
                SYS 0
                RET 0
            """));
    }

    [Fact]
    public void Arguments()
    {
        // the program's name is its first argument
        Assert.Equal("3 prog two\n", Output("""
            .MAIN
                ENTER 0
                SYS 18
                SYS 3
                PUSHIB 32
                SYS 0
                PUSHI0
                SYS 19
                SYS 1
                PUSHIB 32
                SYS 0
                PUSHIB 2
                SYS 19
                SYS 1
                SYS 2
                RET 0
            """, "prog one two"));
    }

    [Fact]
    public void DeepRecursionFaults()
    {
        // without arguments: the call stack (255 calls); with one: the value stack
        Assert.StartsWith("\nfault 0x06", Output(".FUNC Deep\n    ENTER 0\n    CALL Deep\n    RET 0\n" + Main + "    CALL Deep\n" + End));
        Assert.StartsWith("\nfault 0x07", Output(".FUNC Deep\n    ENTER 1\n    CALL Deep\n    RET 1\n" + Main + "    CALL Deep\n" + End));
    }

    [Fact]
    public void ABadFileIsRefused()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("bad", System.Text.Encoding.ASCII.GetBytes("not a program"), (byte)0x20);
        m.Boot();
        Assert.Contains("Bad Binary", m.Command("hvm bad"));
        Assert.Contains("usage: hvm name", m.Command("hvm"));
    }

    [Fact]
    public void AHopperProgramRunsByItsName()
    {
        // the shell runs it through vm (the VM flag), which hands it to hvm with its arguments
        var result = Hasm.Assemble(Main + "    PUSHIB 1\n    SYS 19\n    SYS 1\n    SYS 2\n" + End);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/vm", Builds.Applet("VM/VM.asm").Image, true);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("prog", result.Program!.ToBytes(), (byte)0x20);
        m.Boot();
        Assert.Contains("one\n", m.Command("prog one two").Replace("\r", ""));
        Assert.Contains("one\n", m.Command("vm prog one").Replace("\r", ""));
    }

    [Fact]
    public void CtrlCStopsAProgram()
    {
        var result = Hasm.Assemble(Main + "forever:\n    JMPB forever\n" + End);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("spin", result.Program!.ToBytes(), (byte)0x20);
        m.Boot();
        m.Type("hvm spin\r");
        m.Run(2_000_000);
        m.Type("\x03");
        m.WaitFor("$ ", 10_000_000);
        Assert.Contains("bytes free", m.Command("mem"));
    }

    [Fact]
    public void Fibo()
    {
        Assert.Equal("Fibo (16) = 987\n", Output(File.ReadAllText(TestPaths.Repo("Applets/Hopper/VM/Samples/Fibo.hsa")), "fibo"));
    }

    [Theory]
    [InlineData("Sieve")]
    [InlineData("Mandel")]
    [InlineData("Crunch")]
    public void ScratchSample(string name)
    {
        string text = Run(log, File.ReadAllText(TestPaths.Repo($"Applets/Hopper/VM/Samples/{name}.hsa")), name.ToLowerInvariant(), 4_000_000_000);
        Assert.DoesNotContain("fault", text);
    }
}
