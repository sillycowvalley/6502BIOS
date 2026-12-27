using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The video card's model (TTLSim's Video_Card.md, as Ida models it).</summary>
public class VideoCardTests
{
    private const int White = unchecked((int)0xFFFFFFFF), Black = unchecked((int)0xFF000000), Red = unchecked((int)0xFFFF0000);

    /// <summary>A board whose CPU only counts (NOPs), with a video card.</summary>
    private static (HopperSbcV2 Board, VideoCard Card) Make()
    {
        var board = new HopperSbcV2(HopperSbcV2.FastClockHz, slots: new CardSlots());
        var rom = new byte[HopperSbcV2.RomSize];
        new byte[] { 0x4C, 0x20, 0xE0 }.CopyTo(rom, 0x20);      // JMP $E020
        rom[0x1FFC] = 0x20;
        rom[0x1FFD] = 0xE0;
        board.LoadRom(rom, 0xE000);
        board.Reset();
        var card = new VideoCard(board);
        board.Slots!.Cards.Add(card);
        return (board, card);
    }

    private static void Put(HopperSbcV2 board, VideoCard card, ushort word, params int[] values)
    {
        foreach (int value in values)
        {
            board.RunCycles(20);                                // 1.4 us
            card.Write(word, (ushort)value);
        }
    }

    private static ushort Get(HopperSbcV2 board, VideoCard card)
    {
        board.RunCycles(20);
        return card.Read(VideoCard.DataWord);
    }

    private static void Frame(HopperSbcV2 board, int frames = 1) => board.RunCycles(frames * board.ClockHz * 800 * 525 / VideoCard.DotHz + 20);

    [Fact]
    public void TheTextReadsBackAndTheAddressMovesOn()
    {
        var (board, card) = Make();
        Put(board, card, VideoCard.AddressWord, 0x7FFF);
        Put(board, card, VideoCard.DataWord, 0x1234, 0x5678);   // the last word, then the first
        Put(board, card, VideoCard.AddressWord, 0x7FFF);
        Assert.Equal(0x1234, Get(board, card));
        Assert.Equal(0x5678, Get(board, card));
        Assert.Equal(0, card.Read(VideoCard.AddressWord));
        Assert.Equal(0, card.Read(VideoCard.ControlWord));
        Assert.Equal(0, card.Crowded);
        card.Read(VideoCard.DataWord);
        card.Read(VideoCard.DataWord);                          // no time since the last
        Assert.True(card.Crowded > 0);
    }

    [Fact]
    public void ItDrawsACharacterInItsColoursAndTheCursor()
    {
        var (board, card) = Make();
        Put(board, card, VideoCard.AddressWord, 0x8000 + 'A' * 16);
        Put(board, card, VideoCard.DataWord, 0x81, 0x01);       // the font's low bytes
        Put(board, card, VideoCard.AddressWord, 256 + 2 * 3);   // row 1, column 3
        Put(board, card, VideoCard.DataWord, 0x1FFF, 0x4F00);   // 'A' = 0x41, white on red
        Put(board, card, VideoCard.CursorWord, 0);              // no cursor
        Put(board, card, VideoCard.ControlWord, 0x0001);
        Frame(board);
        Assert.Equal(((byte)'A', 0xFFF, 0xF00), card.Cell(1, 3));
        var dots = new int[VideoCard.Width * VideoCard.Height];
        card.Render(dots);
        int at = 16 * VideoCard.Width + 3 * 8;
        Assert.Equal(new[] { White, Red, Red, Red, Red, Red, Red, White }, dots[at..(at + 8)]);
        at += VideoCard.Width;
        Assert.Equal(new[] { Red, Red, Red, Red, Red, Red, Red, White }, dots[at..(at + 8)]);

        Put(board, card, VideoCard.CursorWord, 0x8000 | 1 << 8 | 4);
        Assert.Equal((true, 1, 3), card.Cursor);
        card.Render(dots);
        Assert.Equal(new[] { White, White, Red, Red, Red, Red, Red, White }, dots[at..(at + 8)]);
        Frame(board, 32);                                       // the blink's other half
        card.Render(dots);
        Assert.Equal(new[] { Red, Red, Red, Red, Red, Red, Red, White }, dots[at..(at + 8)]);

        Put(board, card, VideoCard.ControlWord, 0);             // off
        card.Render(dots);
        Assert.All(dots, d => Assert.Equal(Black, d));
    }

    [Fact]
    public void TheTopRowAndPageChangeAtTheBlank()
    {
        var (board, card) = Make();
        Put(board, card, VideoCard.ControlWord, 0x0001);
        Frame(board);
        Assert.Equal((0, 0), (card.Page, card.Top));
        while ((board.Cycles * VideoCard.DotHz / board.ClockHz) % (800 * 525) > 800 * 10) board.RunCycles(100);     // a frame's start
        Put(board, card, VideoCard.ControlWord, 1 << 14 | 63 << 8 | 1);
        Assert.Equal((0, 0), (card.Page, card.Top));            // still the old ones
        Frame(board);
        Assert.Equal((1, 63), (card.Page, card.Top));
        Assert.Equal(16_384 + 63 * 256, card.CellAddress(0, 0));
        Assert.Equal(16_384 + 2, card.CellAddress(1, 1));       // the rows wrap
    }

    [Fact]
    public void ResetTurnsItOff()
    {
        var (board, card) = Make();
        Put(board, card, VideoCard.ControlWord, 0x0001);
        Assert.True(card.Enabled);
        card.Reset();
        Assert.False(card.Enabled);
        Assert.Equal("", card.RowText(0));
    }
}
