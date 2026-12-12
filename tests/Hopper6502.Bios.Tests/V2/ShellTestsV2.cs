using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V2;

/// <summary>The shell on the v2 board: DIR, DEL, MEM, FORMAT and program loading through FileLoad.</summary>
public class ShellTestsV2
{
    private const long Free = (65535L - CfDisk.FirstData) * 512;

    /// <summary>The folder FORMAT makes, as DIR lists it.</summary>
    private const string Bin = "BIN/             0\n";
    private readonly ITestOutputHelper log;

    public ShellTestsV2(ITestOutputHelper log) { this.log = log; }

    private string Run(BoardConsole m, string line, long maxCycles = 400_000_000)
    {
        string text = m.Command(line, maxCycles);
        log.WriteLine($"> {line}\n{text}");
        return text;
    }

    [Fact]
    public void DirOnAnEmptyDiskShowsOnlyTheFreeSpace()
    {
        var m = new BiosMachineV2();
        Assert.Equal(Bin + $"{Free} BYTES FREE\n", Run(m, "DIR"));
    }

    [Fact]
    public void DirListsNameSizeAndExecutableMark()
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("HELLO.COM", new byte[700], true);
        m.Disk.Write("BIG.TXT", new byte[100_000], false);
        m.Disk.Write("E.TXT", Array.Empty<byte>(), false);
        m.Boot();
        long free = Free - (2 + 196) * 512;
        Assert.Equal(Bin + "HELLO.COM        700 *\nBIG.TXT          100000\nE.TXT            0\n" + $"{free} BYTES FREE\n", Run(m, "DIR"));
        m.Disk.Check();
    }

    [Fact]
    public void MemShowsHeapAndDiskSpace()
    {
        var m = new BiosMachineV2();
        Assert.Equal($"MEMORY 54526 BYTES FREE\nDISK {Free} BYTES FREE\n", Run(m, "MEM"));
    }

    [Fact]
    public void DelRemovesAFileAndFreesItsSectors()
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("A.TXT", new byte[5000], false);
        m.Disk.Write("B.TXT", new byte[10], false);
        m.Boot();
        Assert.Equal("", Run(m, "DEL A.TXT"));
        Assert.Equal(new[] { "B.TXT" }, m.Disk.Files().Select(f => f.Name));
        Assert.Equal(Free - 512, m.Disk.FreeBytes);
        m.Disk.Check();
        Assert.Equal("FILE NOT FOUND\n", Run(m, "DEL A.TXT"));
        Assert.Equal("FILENAME EXPECTED\n", Run(m, "DEL"));
    }

    [Fact]
    public void FormatAsksFirstThenErasesEverything()
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("A.TXT", new byte[600], false);
        m.Boot();
        m.Mark();
        m.Type("FORMAT\r");
        m.WaitFor("FORMAT DISK (Y/N)? ");
        m.Type("N");
        m.WaitFor("> ");
        Assert.Single(m.Disk.Files());
        m.Mark();
        m.Type("FORMAT\r");
        m.WaitFor("FORMAT DISK (Y/N)? ");
        m.Type("Y");
        m.WaitFor("> ", 400_000_000);
        Assert.Empty(m.Disk.Files());
        Assert.Equal(new[] { "/BIN" }, m.Disk.Folders().Select(f => f.Path));
        m.Disk.Check();
        Assert.Equal(Bin + $"{Free} BYTES FREE\n", Run(m, "DIR"));
    }

    [Fact]
    public void FormatMakesABlankCardUsable()
    {
        var m = new BiosMachineV2(format: false, cardSectors: 4096);
        Assert.Equal("DISK ERROR\n", Run(m, "DIR"));
        m.Mark();
        m.Type("FORMAT\r");
        m.WaitFor("(Y/N)? ");
        m.Type("Y");
        m.WaitFor("> ", 400_000_000);
        var disk = m.Disk;
        Assert.Equal(4096, disk.Volume);
        disk.Check();
        Assert.Equal(Bin + $"{(4096 - CfDisk.FirstData) * 512} BYTES FREE\n", Run(m, "DIR"));
    }

    [Fact]
    public void ProgramsLoadWithFileLoadAndRun()
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.Boot();
        Assert.Equal("01 [SYSTEST]0\n", Run(m, "SYSTEST"));
        Assert.Equal("MEMORY 54526 BYTES FREE\nDISK " + m.Disk.FreeBytes + " BYTES FREE\n", Run(m, "MEM"));
    }

    [Fact]
    public void AProgramTooBigForRamIsRefused()
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("HUGE.COM", new byte[0xD501], true);              // 0x0B00 + 0xD501 > 0xE000
        m.Boot();
        Assert.Equal("OUT OF MEMORY\n", Run(m, "HUGE"));
        Assert.Contains("MEMORY 54526 BYTES FREE", Run(m, "MEM"));
    }

    [Fact]
    public void AnEmptyProgramDoesNothing()
    {
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("NOTHING.COM", Array.Empty<byte>(), true);
        m.Boot();
        Assert.Equal("", Run(m, "NOTHING"));
    }

    [Fact]
    public void UnknownCommandIsFileNotFound()
    {
        var m = new BiosMachineV2();
        Assert.Equal("FILE NOT FOUND\n", Run(m, "NOPE"));
        Assert.Equal("FILENAME TOO LONG\n", Run(m, "ABCDEFGHIJKLMNOP"));
    }

    [Fact]
    public void LineEditingAndClsWorkAsOnV1()
    {
        var m = new BiosMachineV2();
        Assert.Equal("\x1b[2J\x1b[H", Run(m, "CLS"));
        m.Mark();
        m.Type("DIX\x08R\r");
        Assert.Contains("BYTES FREE", m.WaitFor("> "));
    }

    [Fact]
    public void ExitStopsTheShell()
    {
        var m = new BiosMachineV2();
        m.Type("EXIT\r");
        m.Run(2_000_000);
        Assert.True(m.Sbc.Cpu.Stopped);
    }
}
