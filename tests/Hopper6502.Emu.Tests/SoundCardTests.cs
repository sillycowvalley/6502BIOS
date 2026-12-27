using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The sound card's model (TTLSim's Reggie16_Sound_Card.md, as Ida models it).</summary>
public class SoundCardTests
{
    /// <summary>A board whose CPU only counts (NOPs), with a sound card.</summary>
    private static (HopperSbcV2 Board, SoundCard Card) Make()
    {
        var board = new HopperSbcV2(HopperSbcV2.FastClockHz, slots: new CardSlots());
        var rom = new byte[HopperSbcV2.RomSize];
        new byte[] { 0x4C, 0x20, 0xE0 }.CopyTo(rom, 0x20);      // JMP $E020
        rom[0x1FFC] = 0x20;
        rom[0x1FFD] = 0xE0;
        board.LoadRom(rom, 0xE000);
        board.Reset();
        var card = new SoundCard(board);
        board.Slots!.Cards.Add(card);
        return (board, card);
    }

    private static void Put(HopperSbcV2 board, SoundCard card, ushort address, ushort value)
    {
        board.RunCycles(30);                                    // 2 us
        card.Write(address, value);
    }

    [Fact]
    public void TheLowByteReachesTheRegisterSelected()
    {
        var (board, card) = Make();
        Put(board, card, SoundCard.RegisterWord, 0xAB07);
        Put(board, card, SoundCard.ValueWord, 0xCD3E);
        Put(board, card, SoundCard.ValueWord, 0x003F);          // the register stays selected
        Assert.Equal(new[] { (7, 0x3E), (7, 0x3F) }, card.Writes.Select(w => (w.Register, (int)w.Value)));
        Assert.Equal(0x3F, card.Registers[7]);
        Assert.Equal(0, card.Read(SoundCard.ValueWord));
        Assert.Equal(0, card.Crowded);
        card.Reset();
        Assert.All(card.Registers, r => Assert.Equal(0, r));
    }

    [Fact]
    public void ItCountsStraysAndCrowdedWrites()
    {
        var (board, card) = Make();
        Put(board, card, SoundCard.ValueWord, 1);               // none selected yet
        Put(board, card, SoundCard.RegisterWord, 16);
        Put(board, card, SoundCard.ValueWord, 1);               // 16 selects none
        Assert.Equal(2, card.Strays);
        Assert.Empty(card.Writes);
        Assert.Equal(0, card.Crowded);
        card.Write(SoundCard.RegisterWord, 1);                  // no time since the last
        Assert.Equal(1, card.Crowded);
    }
}
