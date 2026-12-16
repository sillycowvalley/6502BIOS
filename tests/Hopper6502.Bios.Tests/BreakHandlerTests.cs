using System.Text;
using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The program's break handler (BIOS 1.5, Address.BreakVector at 0x0643; Docs/API.md, "Break handler"):
/// on Ctrl+C or the NMI button the BIOS sends a program that set one there, wherever it is, but
/// never in the middle of a BIOS call: a break inside a call waits for the call's return. cc's and
/// pas's programs set theirs (cbreak, PRuntime.Break) at their start; CcTests and PasTests break
/// their loops and recursions. Programs that set none behave as before: they poll IsBreak.
/// </summary>
public class BreakHandlerTests
{
    private const ushort BreakVector = 0x0643;
    private const ushort ExitStatus = 0x0642;
    private readonly ITestOutputHelper log;

    public BreakHandlerTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>
    /// A C program writing a file in a loop, broken while the BIOS is writing a sector of it: the
    /// call finishes, then the program goes to cbreak() (by the call's return, for the NMI, which
    /// comes at once), prints nothing more and the file system is whole.
    /// </summary>
    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void ABreakDuringAFileWriteWaitsForTheCall(bool nmi)
    {
        const string source = "void main() {\n    FILE* fp;\n    int i;\n    fp = fopen(\"big.txt\", \"w\");\n    printf(\"go\\n\");\n" +
                              "    for (i = 0; i < 30000; i++) {\n        fputc('x', fp);\n    }\n    fclose(fp);\n    printf(\"done\\n\");\n}\n";
        var m = CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c"), ("c/big.c", source));
        CcTests.Compile(m, "big");
        var bios = Builds.Bios();
        ushort write = (ushort)bios.Methods.Single(s => s.Name == "CompactFlash.WriteSector").Address;
        m.Mark();
        m.Type("/c/big\r");
        m.WaitFor("go\n", 50_000_000);
        Assert.NotEqual(0, m.Sbc.PeekRam((ushort)(BreakVector + 1)));                    // cbreak is the handler
        m.Sbc.Breakpoints.Add(write);
        Assert.Equal(RunResult.Breakpoint, m.Sbc.RunCycles(200_000_000));               // inside FPutC, writing a sector
        m.Sbc.Breakpoints.Clear();
        if (nmi) m.Sbc.PressNmi(); else m.Type("\x03");

        // step to the program's code: the first instruction there is cbreak's, after the BIOS call
        string last = "";
        for (int steps = 0; ; steps++)
        {
            Assert.True(steps < 2_000_000, "the program never got its break");
            ushort pc = m.Sbc.Cpu.PC;
            if (pc >= 0x0B00 && pc < 0xE000) break;
            if (pc >= 0xE000) last = bios.MethodAt(pc)?.Name ?? last;
            m.Sbc.Step();
        }
        ushort at = m.Sbc.Cpu.PC;
        log.WriteLine($"{(nmi ? "NMI" : "Ctrl+C")}: into the program at 0x{at:X4} from {last}");
        Assert.Equal(new byte[] { 0xA6, 0x66, 0x9A }, m.Sbc.PeekMemory(at, 3));        // cbreak: LDX 0x66, TXS
        if (nmi) Assert.Equal("SysCalls.toHandler", last);                              // by the call's return
        Assert.Equal(0, m.Sbc.PeekRam((ushort)(BreakVector + 1)));                       // the handler is spent

        string text = m.WaitFor("$ ", 100_000_000).Replace("\r", "");
        log.WriteLine(text);
        Assert.DoesNotContain("done", text);
        Assert.Equal(0, m.Sbc.PeekRam(ExitStatus));
        m.Disk.Check();
        Assert.Contains("bytes free", m.Command("mem"));                                  // and the board carries on
    }

    /// <summary>
    /// A break a program takes itself is not sent to its handler: getch() returns Ctrl+C (3) to a
    /// C program waiting for a key (Applets/C/Tools/Capture.c aborts that way), which carries on.
    /// </summary>
    [Fact]
    public void GetchTakesCtrlCAsAKey()
    {
        const string source = "void main() {\n    int c;\n    printf(\"go\\n\");\n    c = getch();\n    printf(\"%d\\n\", c);\n}\n";
        var m = CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c"), ("c/key.c", source));
        CcTests.Compile(m, "key");
        m.Mark();
        m.Type("/c/key\r");
        m.WaitFor("go\n", 50_000_000);
        m.Run(10_000_000);
        m.Type("\x03");
        string text = m.WaitFor("$ ", 50_000_000).Replace("\r", "");
        Assert.Equal("3\n/c $ ", text);
    }

    /// <summary>
    /// A program that sets no handler is as before: the break flag is set and it polls IsBreak
    /// (tests/TestData/Applets/Hello/spin.asm, built on the board). The handler of the C program
    /// that ran before it is gone.
    /// </summary>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void AProgramWithoutAHandlerPollsAsBefore(bool nmi)
    {
        string spin = File.ReadAllText(TestPaths.Repo("tests/TestData/Applets/Hello/spin.asm"));
        var m = CcTests.Card(TestPaths.Repo("Applets/C/Samples/hello.c"), ("c/spin.asm", spin));
        CcTests.Compile(m, "hello");
        Assert.Contains("Hello World!", m.Command("/c/hello", 50_000_000));
        Assert.Equal(0, m.Sbc.PeekRam((ushort)(BreakVector + 1)));                        // gone with hello
        string built = m.Command("asm spin.asm spin", 4_000_000_000) + m.FollowChain();
        Assert.Contains("spin: ", built);
        m.Mark();
        m.Type("/c/spin\r");
        m.WaitFor("Spinning\n", 50_000_000);
        Assert.Equal(0, m.Sbc.PeekRam((ushort)(BreakVector + 1)));                        // spin sets none
        m.Run(10_000_000);
        if (nmi) m.Sbc.PressNmi(); else m.Type("\x03");
        string text = m.WaitFor("$ ", 50_000_000).Replace("\r", "");
        Assert.Equal("Break\n/c $ ", text);                                                 // it saw the break itself
    }
}
