using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The keyboard and mouse card's model (TTLSim's Input_Module.md, as Ida models it).</summary>
public class InputCardTests
{
    /// <summary>A board whose CPU only counts (NOPs, interrupts off), with the card set up as its driver does.</summary>
    private static (HopperSbcV2 Board, InputCard Card) Make()
    {
        var board = new HopperSbcV2(HopperSbcV2.FastClockHz, slots: new CardSlots());
        var rom = new byte[HopperSbcV2.RomSize];
        new byte[] { 0x4C, 0x20, 0xE0 }.CopyTo(rom, 0x20);      // JMP $E020
        rom[0x1FFC] = 0x20;
        rom[0x1FFD] = 0xE0;
        board.LoadRom(rom, 0xE000);
        board.Reset();
        var card = new InputCard(board);
        board.Slots!.Cards.Add(card);
        foreach (var (register, value) in new[] { (3, 0x80), (0, 1), (1, 0), (3, 3), (2, 0x87), (1, 1) })
            card.Write((ushort)(InputCard.BaseWord + register), (ushort)value);
        return (board, card);
    }

    private static byte[] Drain(InputCard card)
    {
        var bytes = new List<byte>();
        while ((card.Read(InputCard.BaseWord + 5) & 1) != 0) bytes.Add((byte)card.Read(InputCard.BaseWord));
        return bytes.ToArray();
    }

    private static void Milliseconds(HopperSbcV2 board, double ms) => board.RunCycles((long)(ms * board.ClockHz / 1000));

    [Fact]
    public void AKeyIsAReportDownAndOneUp()
    {
        var (board, card) = Make();
        card.Press(0x04, InputCard.LeftShift);                  // four reports: Shift, A, A up, Shift up
        Assert.Equal(4, card.Pending);
        Milliseconds(board, 0.5);
        Assert.False(card.Irq);                                 // five bytes: under the trigger of eight
        Milliseconds(board, 0.3);
        Assert.True(card.Irq);
        Milliseconds(board, 0.4);
        Assert.Equal(new byte[] { 0x57, 0xAB, 1, 2, 0, 0, 0, 0, 0, 0, 0 }, Drain(card));
        Assert.False(card.Irq);
        Milliseconds(board, 9);
        Assert.Equal(new byte[] { 0x57, 0xAB, 1, 2, 0, 4, 0, 0, 0, 0, 0 }, Drain(card));
        Milliseconds(board, 9);
        Assert.Equal(new byte[] { 0x57, 0xAB, 1, 2, 0, 0, 0, 0, 0, 0, 0 }, Drain(card));
        Milliseconds(board, 9);
        Assert.Equal(new byte[] { 0x57, 0xAB, 1, 0, 0, 0, 0, 0, 0, 0, 0 }, Drain(card));
        Assert.Equal(0, card.Pending);
    }

    [Fact]
    public void ThePcsRepeatsAndMoreThanSixKeysSendNothing()
    {
        var (_, card) = Make();
        for (int usage = 0x04; usage < 0x0A; usage++) card.KeyDown(usage);
        Assert.Equal(6, card.Pending);
        card.KeyDown(0x04);
        card.KeyDown(0x0A);
        card.KeyUp(0x0A);
        Assert.Equal(6, card.Pending);
        card.AllKeysUp();
        card.AllKeysUp();
        Assert.Equal(7, card.Pending);
    }

    [Fact]
    public void TheMouseMovesInSignedBytes()
    {
        var (board, card) = Make();
        card.MouseButton(1, true);
        card.MouseMove(-130, 5, 1);
        Assert.Equal(3, card.Pending);
        Milliseconds(board, 2);
        Assert.Equal(new byte[] { 0x57, 0xAB, 2, 2, 0, 0, 0 }, Drain(card));
        Milliseconds(board, 9);
        Assert.Equal(new byte[] { 0x57, 0xAB, 2, 2, 0x81, 5, 1 }, Drain(card));
        Milliseconds(board, 9);
        Assert.Equal(new byte[] { 0x57, 0xAB, 2, 2, 0xFD, 0, 0 }, Drain(card));
    }

    [Fact]
    public void AFullFifoLosesBytes()
    {
        var (board, card) = Make();
        for (int i = 0; i < 4; i++) card.KeyDown(0x04 + i);
        Milliseconds(board, 40);
        Assert.Equal(28, card.Uart.OverrunCount);               // 44 bytes, 16 kept
        Assert.Equal(3, card.Read(InputCard.BaseWord + 5) & 3);
        card.Reset();
        Assert.False(card.Irq);
        Assert.Empty(Drain(card));
    }
}
