using System.Text;
using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests.V3;

/// <summary>The v3 shell's FLASH command: a BIOS sent as Intel HEX, written to the flash at 0x0C000-0x0FFFF.</summary>
public class FlashCommandTestsV3
{
    private static string Flash(BoardConsole m, string hex)
    {
        m.Mark();
        m.Type("FLASH\r");
        m.WaitFor("FLASH\n");
        m.WaitFor("SEND HEX:\n");
        m.Type(hex);
        return m.WaitFor("> ", 2_000_000_000)[..^2];
    }

    private static string Record(int address, params byte[] data)
    {
        int sum = data.Length + (address >> 8) + (address & 0xFF);
        var sb = new StringBuilder($":{data.Length:X2}{address:X4}00");
        foreach (byte b in data) { sb.Append(b.ToString("X2")); sum += b; }
        return sb.Append(((-sum) & 0xFF).ToString("X2")).Append("\r\n").ToString();
    }

    private const string End = ":00000001FF\r\n";

    [Fact]
    public void RecordsGoToTheFlashAndTheGapsAreErased()
    {
        var m = new BiosMachineV3();
        var flash = m.Sbc.Flash.Data;
        string text = Flash(m, Record(0xE000, 1, 2, 3) + Record(0xFFFA, 0x00, 0xE0, 0x00, 0xE0, 0x00, 0xE0) + End);
        Assert.Contains("FLASHED: PRESS RESET\n", text);
        Assert.Equal(new byte[] { 1, 2, 3, 0xFF }, flash.Skip(0xE000).Take(4));
        Assert.All(flash.Skip(0xC000).Take(0x2000), b => Assert.Equal(0xFF, b));   // the bank: no records, erased
        Assert.All(flash.Skip(0xE003).Take(0xFFFA - 0xE003), b => Assert.Equal(0xFF, b));
        Assert.Equal(new byte[] { 0x00, 0xE0, 0x00, 0xE0, 0x00, 0xE0 }, flash.Skip(0xFFFA).Take(6));
        Assert.Equal(HopperSbcV3.NormalBank, m.Sbc.Bank);
    }

    [Fact]
    public void ANewBiosBootsAfterReset()
    {
        var m = new BiosMachineV3();
        Array.Fill(m.Sbc.Flash.Data, (byte)0x00, 0xC000, 0x4000);   // the old image: anything
        string text = Flash(m, Builds.BiosV3.ToIntelHex());
        Assert.Contains("FLASHED: PRESS RESET\n", text);
        var bios = Builds.BiosV3;
        Assert.Equal(bios.Image, m.Sbc.Flash.Data.Skip(0xC000).Take(0x4000));
        m.Mark();
        Assert.Contains("SYSTEM READY\n", m.Boot());
        Assert.Contains("DISK 491520 BYTES FREE", m.Command("MEM"));  // the files survived
    }

    [Fact]
    public void ARecordOutsideTheBiosIsRefused()
    {
        var m = new BiosMachineV3();
        byte before = m.Sbc.Flash.Data[0xE000];
        string text = Flash(m, Record(0xBFFF, 1, 2) + End);
        Assert.Contains("BAD HEX\n", text);
        Assert.Equal(before, m.Sbc.Flash.Data[0xE000]);                 // nothing erased or written
    }

    [Fact]
    public void TheV2ShellHasNoFlashCommand()
    {
        var m = new BiosMachineV2();
        Assert.Contains("FILE NOT FOUND", m.Command("FLASH"));
    }
}
