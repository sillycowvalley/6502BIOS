using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests.V3;

/// <summary>The v3 BIOS's bank register at reset and its flash calls (FlashErase, FlashWrite).</summary>
public class FlashTestsV3
{
    private const byte FlashErase = 0x74, FlashWrite = 0x76;         // call IDs are even: twice the call's number
    private const ushort Code = 0x0B00, Source = 0x0C00, Flags = 0x70;

    /// <summary>Calls a system call from RAM, as an applet would, and spins. Returns the flags it returned (C = bit 0).</summary>
    private static byte Call(BiosMachineV3 m, byte id, int flashAddress, ushort source = 0, int length = 0)
    {
        var sbc = m.Sbc;
        sbc.LoadRam(new byte[]
        {
            0xA2, id,               // LDX #id
            0x20, 0x20, 0x0B,       // JSR stub
            0x08, 0x68,             // PHP : PLA
            0x85, (byte)Flags,      // STA flags
            0x80, 0xFE,             // BRA * (not STP: a second call on the same board must run)
        }, Code);
        sbc.LoadRam(new byte[] { 0x6C, 0x22, 0x00 }, Code + 0x20);  // stub: JMP [BIOSDISPATCH]
        sbc.Write(0x12, (byte)flashAddress);                         // TOP0-TOP2
        sbc.Write(0x13, (byte)(flashAddress >> 8));
        sbc.Write(0x14, (byte)(flashAddress >> 16));
        sbc.Write(0x1A, (byte)source);                               // IDX
        sbc.Write(0x1B, (byte)(source >> 8));
        sbc.Write(0x10, (byte)length);                               // ACC
        sbc.Write(0x11, (byte)(length >> 8));
        sbc.Cpu.PC = Code;
        for (int i = 0; i < 5000 && sbc.Cpu.PC != Code + 9; i++) sbc.RunCycles(10_000);
        Assert.Equal(Code + 9, sbc.Cpu.PC);
        return sbc.PeekRam(Flags);
    }

    [Fact]
    public void ResetLeavesTheNormalBankIn()
    {
        var m = new BiosMachineV3();
        Assert.Equal(HopperSbcV3.NormalBank, m.Sbc.Bank);
        Assert.Equal(HopperSbcV3.NormalBank, m.Sbc.Read(HopperSbcV3.BankRegister));
    }

    [Fact]
    public void EraseAndWriteASector()
    {
        var m = new BiosMachineV3();
        var flash = m.Sbc.Flash.Data;
        Array.Fill(flash, (byte)0x00, 0x10000, 0x1000);
        flash[0x11000] = 0x00;

        Assert.Equal(1, Call(m, FlashErase, 0x10123) & 1);          // any address in the 4K sector
        Assert.All(flash.Skip(0x10000).Take(0x1000), b => Assert.Equal(0xFF, b));
        Assert.Equal(0x00, flash[0x11000]);                          // the next sector is untouched
        Assert.Equal(HopperSbcV3.NormalBank, m.Sbc.Bank);            // the bank register put back

        byte[] data = { 0x12, 0x34, 0x56, 0x78, 0x9A };
        m.Sbc.LoadRam(data, Source);
        Assert.Equal(1, Call(m, FlashWrite, 0x11FFE, Source, data.Length) & 1);   // across two 8K flash pages
        Assert.Equal(data, flash.Skip(0x11FFE).Take(data.Length));
        Assert.Equal(0x11FFE + data.Length, m.Sbc.PeekRam(0x12) | m.Sbc.PeekRam(0x13) << 8 | m.Sbc.PeekRam(0x14) << 16);
        Assert.Equal(HopperSbcV3.NormalBank, m.Sbc.Bank);
    }

    [Fact]
    public void WritingOverZerosFails()
    {
        var m = new BiosMachineV3();
        m.Sbc.Flash.Data[0x20000] = 0x00;                            // not erased: a 1 cannot be programmed
        m.Sbc.LoadRam(new byte[] { 0xFF }, Source);
        Assert.Equal(0, Call(m, FlashWrite, 0x20000, Source, 1) & 1);
        Assert.Equal(0x17, m.Sbc.PeekRam(0x01));                     // LastError = FlashError
        Assert.Equal(HopperSbcV3.NormalBank, m.Sbc.Bank);
    }
}
