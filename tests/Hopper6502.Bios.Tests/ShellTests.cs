using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The shell on the v2 board: the prompt, the built-in commands (cd, hex, mem, format, clear,
/// exit), the line editor, and running programs (from the current folder, then /bin; VM programs
/// through vm). ls, rm and the rest are programs in /bin (CommandTests).
/// </summary>
public class ShellTests
{
    private const long Free = (65535L - CfDisk.FirstData) * 512;
    private readonly ITestOutputHelper log;

    public ShellTests(ITestOutputHelper log) { this.log = log; }

    private string Run(BoardConsole m, string line, long maxCycles = 400_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine($"$ {line}\n{text}");
        return text;
    }

    private static byte[] SysTest => Builds.Applet("SysCallTest/SysTest.asm").Image;

    [Fact]
    public void ThePromptIsTheCurrentFolderAndADollar()
    {
        var m = new BiosMachine(boot: false);
        Assert.EndsWith("\n/ $ ", m.Boot());
        m.Mark();
        m.Type("cd bin\r");
        Assert.Equal("cd bin\n/bin $ ", m.WaitFor("$ "));
    }

    [Fact]
    public void MemShowsHeapAndDiskSpace()
    {
        var m = new BiosMachine();
        Assert.Equal($"memory 54526 bytes free\ndisk {Free} bytes free\n", Run(m, "mem"));
    }

    [Fact]
    public void FormatAsksFirstThenErasesEverything()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("a.txt", new byte[600], false);
        m.Boot();
        m.Mark();
        m.Type("format\r");
        m.WaitFor("format disk (y/n)? ");
        m.Type("n");
        Assert.StartsWith("n\n", m.WaitFor("$ "));         // the key is echoed as typed
        Assert.Single(m.Disk.Files());
        m.Mark();
        m.Type("format\r");
        m.WaitFor("format disk (y/n)? ");
        m.Type("y");
        Assert.StartsWith("y\n", m.WaitFor("$ ", 400_000_000));
        Assert.Empty(m.Disk.Files());
        Assert.Equal(new[] { "/bin" }, m.Disk.Folders().Select(f => f.Path));
        m.Disk.Check();
        Assert.Equal($"memory 54526 bytes free\ndisk {Free} bytes free\n", Run(m, "mem"));
    }

    [Fact]
    public void FormatMakesABlankCardUsable()
    {
        var m = new BiosMachine(format: false, cardSectors: 4096);
        Assert.Equal("memory 54526 bytes free\ndisk not formatted\n", Run(m, "mem"));
        m.Mark();
        m.Type("format\r");
        m.WaitFor("(y/n)? ");
        m.Type("Y");                                                      // either case
        m.WaitFor("$ ", 400_000_000);
        var disk = m.Disk;
        Assert.Equal(4096, disk.Volume);
        disk.Check();
        Assert.Equal($"memory 54526 bytes free\ndisk {(4096 - CfDisk.FirstData) * 512} bytes free\n", Run(m, "mem"));
    }

    [Fact]
    public void ProgramsLoadWithFileLoadAndRun()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("systest", SysTest, true);
        m.Boot();
        Assert.Equal("01 [systest]0\n", Run(m, "systest"));
        Assert.Equal("memory 54526 bytes free\ndisk " + m.Disk.FreeBytes + " bytes free\n", Run(m, "mem"));
    }

    [Fact]
    public void NamesAreCaseSensitive()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("systest", SysTest, true);
        m.Boot();
        Assert.Equal("file not found\n", Run(m, "SYSTEST"));
        Assert.Equal("file not found\n", Run(m, "MEM"));                  // not the built-in mem
    }

    [Fact]
    public void AProgramIsFoundInTheCurrentFolderThenInBin()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/systest", SysTest, true);
        m.Disk.Write("bin/x", SysTest, true);
        m.Disk.Write("x", new byte[] { 0x60 }, true);                     // RTS: prints nothing
        m.Disk.MakeFolder("w");
        m.Boot();
        Assert.Equal("01 [systest]0\n", Run(m, "systest"));
        Assert.Equal("", Run(m, "x"));                                    // the current folder's
        Assert.Equal("", Run(m, "cd w"));
        Assert.Equal("01 [x]0\n", Run(m, "x"));                           // /bin's
        Assert.Equal("01 [/bin/x]0\n", Run(m, "/bin/x"));                 // a path runs as written
        Assert.Equal("file not found\n", Run(m, "bin/x"));                // not in /w/bin
    }

    [Fact]
    public void ADataFileIsNotRun()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("notes", new byte[] { 0x60 }, false);
        m.Boot();
        Assert.Equal("file not found\n", Run(m, "notes"));
    }

    [Fact]
    public void AVmProgramRunsThroughVm()
    {
        // VM programs carry the VM flag; the shell runs "vm path args" (vm from the current folder or /bin)
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/vm", SysTest, true);                            // a stand-in vm that prints its arguments
        m.Disk.Write("prog", new byte[] { 1, 2, 3 }, 0x20);
        m.Disk.Write("bin/tool", new byte[] { 1, 2, 3 }, 0x20);
        m.Boot();
        Assert.Equal("03 [vm] [prog] [a1]0\n", Run(m, "prog a1"));
        Assert.Equal("04 [vm] [/bin/tool] [x] [y]0\n", Run(m, "tool x y"));
        Assert.Equal("02 [vm] [./prog]0\n", Run(m, "./prog"));
    }

    [Fact]
    public void AProgramTooBigForRamIsRefused()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("huge", new byte[0xD501], true);                    // 0x0B00 + 0xD501 > 0xE000
        m.Boot();
        Assert.Equal("out of memory\n", Run(m, "huge"));
        Assert.Contains("memory 54526 bytes free", Run(m, "mem"));
    }

    [Fact]
    public void AnEmptyProgramDoesNothing()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("nothing", Array.Empty<byte>(), true);
        m.Boot();
        Assert.Equal("", Run(m, "nothing"));
    }

    [Fact]
    public void BadProgramNamesAreReported()
    {
        var m = new BiosMachine();
        Assert.Equal("file not found\n", Run(m, "nope"));
        Assert.Equal("filename too long\n", Run(m, "abcdefghijklmnop"));       // 16 characters (15 is the most)
        Assert.Equal("file not found\n", Run(m, "abcdefghijklmno"));
    }

    [Fact]
    public void ClearAndBackspaceWork()
    {
        var m = new BiosMachine();
        m.Mark();
        m.Type("clear\r");
        Assert.Equal("clear\n\x1b[2J\x1b[H/ $ ", m.WaitFor("$ "));     // the prompt follows on the cleared screen
        m.Mark();
        m.Type("mex\x08m\r");
        Assert.Contains("bytes free", m.WaitFor("$ "));
    }

    [Fact]
    public void ExitStopsTheShell()
    {
        var m = new BiosMachine();
        m.Type("exit\r");
        m.Run(2_000_000);
        Assert.True(m.Sbc.Cpu.Stopped);
    }

    [Fact]
    public void LineEditing()
    {
        var m = new BiosMachine();
        // leading spaces and characters that cannot be in a path are dropped; case is kept;
        // '/', '-' and '.' are kept; backspace rubs out
        m.Mark();
        m.Type("  ls -a/b.c!\r");
        Assert.StartsWith("ls -a/b.c\n", m.WaitFor("$ "));
        m.Mark();
        m.Type("me!m\bx\bm\r");
        string echo = m.WaitFor("$ ");
        Assert.StartsWith("mem\b \bx\b \bm\nmemory", echo);
    }

    [Fact]
    public void BackspaceClearsTheLineBuffer()
    {
        var m = new BiosMachine();
        // "mem xyz" rubbed out to "mem": the old argument must not survive in LineBuffer
        m.Command("mem xyz\b\b\b\b");
        Assert.Equal(3, m.Sbc.Peek(0x2A));                    // ArgLength
        for (int i = 3; i < 7; i++) Assert.Equal(0, m.Sbc.Peek((ushort)(0x0700 + i)));   // what was typed there
    }

    [Fact]
    public void CtrlCAbandonsTheLine()
    {
        var m = new BiosMachine();
        m.Mark();
        m.Type("mem\x03");
        Assert.Equal("mem\n/ $ ", m.WaitFor("$ "));
    }

    [Fact]
    public void EscapeSequencesAreIgnored()
    {
        var m = new BiosMachine();
        m.Mark();
        m.Type("m\x1b[Ae\x1b[1;5Cm\x1bOD\r");
        Assert.StartsWith("mem\nmemory", m.WaitFor("$ "));
    }

    [Fact]
    public void LongLinesStopAt63Characters()
    {
        var m = new BiosMachine();
        m.Command("a " + new string('b', 70));
        Assert.Equal(63, m.Sbc.Peek(0x2A));
    }
}
