using System.Text;
using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502.Integration.Tests;

/// <summary>
/// The Hopper 6502 SBC v2 without the BIOS: tests/TestData/BoardV2/CfTest.asm, a ROM program that
/// copies itself to RAM, switches the ROM off, prints over the 16550 and reads and writes a
/// CompactFlash sector, run on the emulated v2 board.
/// </summary>
public class BoardV2Tests
{
    private const string Program = "tests/TestData/BoardV2/CfTest.asm";

    private static (HopperSbcV2 Sbc, StringBuilder Output) Boot(long clockHz = 8_000_000)
    {
        var options = new AssemblerOptions { Defines = new(AssemblerOptions.HopperSbcDefinesFor(2)) };
        var rom = Assembler.Assemble(Path.Combine(Board.Root, Program), options);
        Assert.True(rom.Success, string.Join(Environment.NewLine, rom.Messages.Take(20)));
        Assert.Equal(0xE000, rom.Origin);

        var sbc = new HopperSbcV2(clockHz, cardSectors: 2048);
        Encoding.ASCII.GetBytes("HOP2").CopyTo(sbc.Card.Image, 0);
        sbc.LoadRom(rom.Image, (ushort)rom.Origin);
        var output = new StringBuilder();
        sbc.Transmitted += b => output.Append((char)b);
        sbc.Reset();
        return (sbc, output);
    }

    [Fact]
    public void RomProgramPrintsAndUsesTheCard()
    {
        var (sbc, output) = Boot();
        Assert.Equal(RunResult.Stopped, sbc.RunCycles(8_000_000));     // one emulated second at most
        Assert.Equal(
            "Hopper 6502 SBC v2\n" +
            "ROM copied to RAM, ROM off\n" +
            "Sector 0: 48 4F 50 32\n" +
            "CF sector 1 write and read: OK\n", output.ToString());
        Assert.False(sbc.RomEnabled);
        for (int i = 0; i < 512; i++) Assert.Equal((byte)(i < 256 ? i ^ 0xA5 : i ^ 0x5A), sbc.Card.Image[512 + i]);
        Assert.True(sbc.Card.EightBit);
        Assert.True(sbc.WaitCycles > 0);
    }

    [Fact]
    public void WithoutACardItSaysSo()
    {
        var (sbc, output) = Boot();
        sbc.CardInserted = false;
        sbc.Reset();
        sbc.RunCycles(8_000_000);
        Assert.EndsWith("No card\n", output.ToString());
    }
}
