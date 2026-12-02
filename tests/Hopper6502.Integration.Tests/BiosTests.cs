using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502.Integration.Tests;

/// <summary>The real BIOS, assembled by our assembler, running on the emulated board.</summary>
public class BiosTests
{
    private static readonly Lazy<AssemblyResult> hello = new(() => Board.AssembleChecked("Applets/Hello/hello.asm"));
    private static readonly Lazy<AssemblyResult> spin = new(() => Board.AssembleChecked("Applets/Hello/spin.asm"));

    [Fact]
    public void BootPrintsBannerMemoryAndPrompt()
    {
        var board = new Board();
        board.Boot();
        string text = board.Output;
        Assert.Contains("HOPPER BIOS", text);
        Assert.Contains("MEMORY:", text);
        Assert.Contains("BYTES AVAILABLE", text);
        Assert.Contains("EEPROM: 64K", text);
        Assert.EndsWith("> ", text);
    }

    [Fact]
    public void MemReportsMemoryAndEeprom()
    {
        var board = new Board();
        board.Boot();
        string text = board.Run("MEM");
        Assert.Matches(@"MEMORY: \d+ BYTES AVAILABLE", text);
        Assert.Matches(@"EEPROM: 64K, \d+ BYTES AVAILABLE", text);
    }

    [Fact]
    public void FormatThenDirShowsAnEmptyDisk()
    {
        var board = new Board();
        board.Boot();
        board.Format();
        string mem = board.Run("MEM");
        Assert.Matches(@"EEPROM: 64K, [1-9]\d+ BYTES AVAILABLE", mem);
        string dir = board.Run("DIR");
        Assert.DoesNotContain("ERROR", dir);
    }

    [Fact]
    public void HexUploadThenRunByName()
    {
        var board = new Board();
        board.Boot();
        board.Format();

        string upload = board.UploadHex("HELLO", hello.Value);
        Assert.Contains($"{hello.Value.Size} BYTES", upload);

        string dir = board.Run("DIR");
        Assert.Contains("HELLO.COM", dir);

        string run = board.Run("HELLO");
        Assert.Contains("Hello, world!", run);
        Assert.DoesNotContain("Argument", run);

        run = board.Run("HELLO THERE");
        Assert.Contains("Hello, world!", run);
        Assert.Contains("Argument: THERE", run);

        // and the BIOS is still alive
        Assert.Matches(@"MEMORY: \d+ BYTES AVAILABLE", board.Run("MEM"));
    }

    [Fact]
    public void VasmAppletRuns()
    {
        var board = new Board();
        board.Boot();
        board.Format();
        AssemblyResult vasm = Board.AssembleChecked("Applets/VM/vasm.asm");
        Assert.Contains($"{vasm.Size} BYTES", board.UploadHex("VASM", vasm));

        string run = board.Run("VASM");
        Assert.Contains("VM Assembler v1.0", run);
        Assert.Matches(@"Memory: \d+", run);
        Assert.Contains("Source Not Found", run);
        Assert.Matches(@"MEMORY: \d+ BYTES AVAILABLE", board.Run("MEM"));
    }

    [Fact]
    public void UnknownCommandIsReported()
    {
        var board = new Board();
        board.Boot();
        board.Format();
        string text = board.Run("NOSUCH");
        Assert.Contains("NOT FOUND", text);
    }

    [Fact]
    public void CtrlCBreaksARunningApplet()
    {
        var board = new Board();
        board.Boot();
        board.Format();
        board.UploadHex("SPIN", spin.Value);

        board.Command("SPIN");
        board.WaitFor("Spinning");
        board.Sbc.RunCycles(1_000_000);
        Assert.DoesNotContain("Break", board.Recent);

        board.Type("\u0003");
        board.WaitFor("Break");
        board.WaitFor("\n> ");
    }

    [Fact]
    public void NmiButtonBreaksARunningApplet()
    {
        var board = new Board();
        board.Boot();
        board.Format();
        board.UploadHex("SPIN", spin.Value);

        board.Command("SPIN");
        board.WaitFor("Spinning");
        board.Sbc.RunCycles(1_000_000);
        Assert.DoesNotContain("Break", board.Recent);

        board.Sbc.PressNmi();
        board.WaitFor("Break");
        board.WaitFor("\n> ");
    }

    [Fact]
    public void FilesSurviveAReset()
    {
        var board = new Board();
        board.Boot();
        board.Format();
        board.UploadHex("HELLO", hello.Value);

        board.Boot(); // reset button: RAM is reinitialised, the EEPROM keeps its contents
        Assert.Contains("HELLO.COM", board.Run("DIR"));
        Assert.Contains("Hello, world!", board.Run("HELLO"));
    }

    [Fact]
    public void DelRemovesAFile()
    {
        var board = new Board();
        board.Boot();
        board.Format();
        board.UploadHex("HELLO", hello.Value);
        board.Run("DEL HELLO.COM");
        Assert.DoesNotContain("HELLO.COM", board.Run("DIR"));
    }
}
