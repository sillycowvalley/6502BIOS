using System.Text;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

public class ShellTests
{
    private readonly ITestOutputHelper log;

    public ShellTests(ITestOutputHelper log) { this.log = log; }

    [Fact]
    public void DirOnAnEmptyDiskShowsOnlyTheFreeSpace()
    {
        var m = new BiosMachine();
        Assert.Equal("64768 BYTES FREE\n", m.Command("DIR"));
    }

    [Fact]
    public void DirListsNameSizeAndExecutableMark()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("HELLO.TXT", Encoding.ASCII.GetBytes("Hello"), false);
        m.Disk.Write("PROG.COM", new byte[300], true);
        m.Boot();
        string dir = m.Command("DIR");
        log.WriteLine(dir);
        Assert.Equal("HELLO.TXT     5\nPROG.COM      300 *\n" + (64768 - 3 * 256) + " BYTES FREE\n", dir);
    }

    [Fact]
    public void MemShowsHeapAndEepromSpace()
    {
        var m = new BiosMachine();
        Assert.Equal("MEMORY 54526 BYTES FREE\nEEPROM 64768 BYTES FREE\n", m.Command("MEM"));
    }

    [Fact]
    public void UnformattedAndMissingEepromAreReported()
    {
        var m = new BiosMachine(format: false);
        Assert.Contains("EEPROM NOT FORMATTED\n", m.Output);
        Assert.Equal("EEPROM ERROR\n", m.Command("DIR"));
        Assert.Equal("EEPROM ERROR\n", m.Command("DEL X"));
    }

    [Fact]
    public void ClsSendsTheVt100Sequence()
    {
        var m = new BiosMachine();
        Assert.Equal("\x1b[2J\x1b[H", m.Command("CLS"));
    }

    [Fact]
    public void UnknownCommandIsFileNotFound()
    {
        var m = new BiosMachine();
        Assert.Equal("FILE NOT FOUND\n", m.Command("NOSUCH"));
        Assert.Equal("FILE NOT FOUND\n", m.Command("NOSUCH.TXT"));
    }

    [Fact]
    public void AnEmptyProgramDoesNothing()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("EMPTY.COM", Array.Empty<byte>(), true);
        m.Boot();
        Assert.Equal("", m.Command("EMPTY"));
        Assert.Equal("", m.Command("EMPTY"));
    }

    [Fact]
    public void BadProgramNamesAreReported()
    {
        var m = new BiosMachine();
        Assert.Equal("FILENAME TOO LONG\n", m.Command("ABCDEFGHIJKLMN"));
        Assert.Equal("FILENAME TOO LONG\n", m.Command("ABCDEFGHIJ"));    // ABCDEFGHIJ.COM is 14 characters
    }

    [Fact]
    public void DelNeedsAnExistingFile()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("A.TXT", new byte[600], false);
        m.Boot();
        Assert.Equal("FILENAME EXPECTED\n", m.Command("DEL"));
        Assert.Equal("FILE NOT FOUND\n", m.Command("DEL B.TXT"));
        Assert.Equal("", m.Command("DEL A.TXT"));
        Assert.Empty(m.Disk.Files());
        Assert.Equal(64768, m.Disk.FreeBytes);
        m.Disk.Check();
    }

    [Fact]
    public void FormatAsksFirst()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("A.TXT", new byte[10], false);
        m.Boot();
        Assert.Equal("FORMAT EEPROM (Y/N)? N\n", Ask(m, "FORMAT", "N"));
        Assert.Single(m.Disk.Files());
        Assert.Equal("FORMAT EEPROM (Y/N)? Y\n", Ask(m, "FORMAT", "y"));
        Assert.Empty(m.Disk.Files());
        m.Disk.Check();
    }

    // types a command that asks a question, answers it and returns the output
    private static string Ask(BiosMachine m, string command, string key)
    {
        m.Mark();
        m.Type(command + "\r");
        m.WaitFor(command + "\n");
        m.WaitFor("? ");
        m.Type(key);
        m.Mark();
        return "FORMAT EEPROM (Y/N)? " + m.WaitFor("> ")[..^2];
    }

    [Fact]
    public void FormatMakesAnUnformattedEepromUsable()
    {
        var m = new BiosMachine(format: false);
        m.Mark();
        m.Type("FORMAT\r");
        m.WaitFor("(Y/N)? ");
        m.Type("Y");
        m.WaitFor("> ");
        m.Disk.Check();
        Assert.Equal("64768 BYTES FREE\n", m.Command("DIR"));
    }

    [Fact]
    public void ExitStopsTheShell()
    {
        var m = new BiosMachine();
        m.Type("EXIT\r");
        m.Run(1_000_000);
        Assert.True(m.Sbc.Cpu.Stopped);
    }

    [Fact]
    public void LineEditing()
    {
        var m = new BiosMachine();
        // leading spaces and other characters are dropped, lower case becomes upper case,
        // backspace rubs out
        m.Mark();
        m.Type("  me!m\bx\bm\r");
        string echo = m.WaitFor("> ");
        Assert.StartsWith("MEM\b \bX\b \bM\nMEMORY", echo);
    }

    [Fact]
    public void BackspaceClearsTheLineBuffer()
    {
        var m = new BiosMachine();
        // "DIR XYZ" rubbed out to "DIR": the old argument must not survive in LineBuffer
        m.Command("DIR XYZ\b\b\b\b");
        Assert.Equal(3, m.Sbc.Peek(0x2A));                    // ArgLength
        for (int i = 3; i < 8; i++) Assert.Equal(0, m.Sbc.Peek((ushort)(0x0700 + i)));
    }

    [Fact]
    public void CtrlCAbandonsTheLine()
    {
        var m = new BiosMachine();
        m.Mark();
        m.Type("MEM\x03");
        Assert.Equal("MEM\n> ", m.WaitFor("> "));
    }

    [Fact]
    public void EscapeSequencesAreIgnored()
    {
        var m = new BiosMachine();
        m.Mark();
        m.Type("M\x1b[AE\x1b[1;5CM\x1bOD\r");
        Assert.StartsWith("MEM\nMEMORY", m.WaitFor("> "));
    }

    [Fact]
    public void LongLinesStopAt63Characters()
    {
        var m = new BiosMachine();
        m.Command("A " + new string('B', 70));
        Assert.Equal(63, m.Sbc.Peek(0x2A));
    }
}
