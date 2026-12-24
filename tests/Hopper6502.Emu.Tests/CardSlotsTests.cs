using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The v3 board's card window (Boards/HopperSBCv3/HopperSBCv3.md).</summary>
public class CardSlotsTests
{
    /// <summary>A card of plain registers, which logs every access.</summary>
    private sealed class RegisterCard : ISlotCard
    {
        private readonly ushort first;
        private readonly ushort[] words;

        public RegisterCard(ushort first, int count)
        {
            this.first = first;
            words = new ushort[count];
        }

        public List<string> Log { get; } = new();

        public bool Answers(ushort address) => address >= first && address < first + words.Length;

        public ushort Read(ushort address)
        {
            Log.Add($"R{address:X4}");
            return words[address - first];
        }

        public void Write(ushort address, ushort value)
        {
            Log.Add($"W{address:X4}={value:X4}");
            words[address - first] = value;
        }

        public void Reset() => Log.Add("reset");
    }

    /// <summary>A v3 board with code at 0xE020, reset.</summary>
    private static HopperSbcV2 Boot(CardSlots slots, byte[] code, long clockHz = HopperSbcV2.FastClockHz)
    {
        var rom = new byte[HopperSbcV2.RomSize];
        code.CopyTo(rom, 0x20);
        rom[0x1FFC] = 0x20;
        rom[0x1FFD] = 0xE0;
        var sbc = new HopperSbcV2(clockHz, slots: slots);
        sbc.LoadRom(rom, 0xE000);
        sbc.Reset();
        return sbc;
    }

    [Theory]
    [InlineData(0x00, 0x3FE8)]   // keyboard and mouse
    [InlineData(0x07, 0x3FEF)]
    [InlineData(0x09, 0x3FC9)]   // GPIO
    [InlineData(0x0D, 0x3FCD)]
    [InlineData(0x0A, 0x3FCA)]   // the real-time clock
    [InlineData(0x0F, 0x3FCF)]   // sound
    [InlineData(0x10, 0x3FE0)]   // video
    [InlineData(0x17, 0x3FE7)]
    [InlineData(0x18, 0x3FD8)]   // free
    [InlineData(0x1F, 0x3FDF)]
    public void EachByteReachesItsWord(int offset, int word) => Assert.Equal(word, CardSlots.WordAddress(offset));

    [Fact]
    public void AWordIsWrittenHighByteFirstAndReadLowByteFirst()
    {
        var slots = new CardSlots();
        var gpio = new RegisterCard(0x3FC9, 5);
        slots.Cards.Add(gpio);
        var sbc = Boot(slots, new byte[]
        {
            0xA9, 0xA5, 0x8D, 0x08, 0xE0,   // LDA #$A5 : STA $E008
            0xA9, 0x5A, 0x8D, 0x0D, 0xE0,   // LDA #$5A : STA $E00D
            0x9C, 0x08, 0xE0,               // STZ $E008   (the high byte out is not the one read back)
            0xAD, 0x0D, 0xE0, 0x85, 0x40,   // LDA $E00D : STA $40
            0xAD, 0x08, 0xE0, 0x85, 0x41,   // LDA $E008 : STA $41
            0xDB,                           // STP
        });
        gpio.Log.Clear();
        Assert.Equal(RunResult.Stopped, sbc.RunCycles(1000));
        Assert.Equal(new[] { "W3FCD=A55A", "R3FCD" }, gpio.Log);
        Assert.Equal(0x5A, sbc.PeekRam(0x40));
        Assert.Equal(0xA5, sbc.PeekRam(0x41));
    }

    /// <summary>The waits TTLSim measures on HopperSBCv3.ttlproj: a card 4 and the high byte 2 at 14.7456 MHz, 3 and 1 at 10 and 8 MHz.</summary>
    [Theory]
    [InlineData(HopperSbcV2.FastClockHz, 0x0D, 4)]
    [InlineData(HopperSbcV2.FastClockHz, 0x08, 2)]
    [InlineData(HopperSbcV2.SlowPartsClockHz, 0x0D, 3)]
    [InlineData(HopperSbcV2.SlowPartsClockHz, 0x08, 1)]
    [InlineData(HopperSbcV2.BringUpClockHz, 0x0D, 3)]
    [InlineData(HopperSbcV2.BringUpClockHz, 0x08, 1)]
    public void TheWindowWaits(long clockHz, byte offset, int waits)
    {
        foreach (byte opcode in new byte[] { 0xAD, 0x8D })              // LDA, STA absolute
        {
            var sbc = Boot(new CardSlots(), new byte[] { 0xEA }, clockHz);
            sbc.LoadRam(new byte[] { opcode, offset, 0xE0 }, 0x0200);   // from RAM, which waits for nothing
            sbc.Cpu.PC = 0x0200;
            Assert.Equal(4 + waits, sbc.Step());
        }
    }

    [Fact]
    public void AnEmptySlotReadsFf()
    {
        var sbc = Boot(new CardSlots(), new byte[] { 0xDB });
        Assert.Equal(0xFF, sbc.Read(0xE010));
        Assert.Equal(0xFF, sbc.Read(0xE008));
        Assert.Equal(HopperSbcV2.V3BoardName, sbc.Name);
    }

    [Fact]
    public void TheWindowHidesTheRamAndResetReachesTheCards()
    {
        var slots = new CardSlots();
        var card = new RegisterCard(0x3FE0, 8);
        slots.Cards.Add(card);
        var sbc = Boot(slots, new byte[] { 0xDB });
        Assert.Contains("reset", card.Log);
        byte under = sbc.PeekRam(0xE010);
        sbc.Write(0xE010, (byte)~under);
        Assert.Equal(under, sbc.PeekRam(0xE010));
        card.Log.Clear();
        sbc.Peek(0xE010);                                               // a debugger's look
        Assert.Empty(card.Log);
        sbc.Idle(0xE010);                                               // a dummy cycle is a read
        Assert.Equal(new[] { "R3FE0" }, card.Log);
    }
}
