namespace Hopper6502.Emu.Tests;

/// <summary>The GPIO card's model against TTLSim's GPIO_Module.md, through the v3 board's window.</summary>
public class GpioCardTests
{
    private static (HopperSbcV2 Board, GpioCard Card) Make()
    {
        var card = new GpioCard();
        var board = new HopperSbcV2(HopperSbcV2.FastClockHz, slots: new CardSlots());
        board.Slots!.Cards.Add(card);
        return (board, card);
    }

    private static void Put(HopperSbcV2 board, ushort address, ushort value)
    {
        board.Write(0xE008, (byte)(value >> 8));
        board.Write(address, (byte)value);
    }

    private static int Get(HopperSbcV2 board, ushort address) => board.Read(address) | board.Read(0xE008) << 8;

    [Fact]
    public void ALineIsAnInputOrTheLatchsLevel()
    {
        var (board, card) = Make();
        card.Inputs = 0xA5C3;
        Put(board, 0xE00D, 0x0FF0);
        Assert.Equal(0xA5C3, Get(board, 0xE00D));           // no line is an output yet
        Put(board, 0xE009, 0x00FF);
        Assert.Equal(0x00FF, Get(board, 0xE009));
        Assert.Equal(0xA5F0, Get(board, 0xE00D));
        Put(board, 0xE009, 0xFF00);
        Assert.Equal(0x0FC3, Get(board, 0xE00D));
    }

    [Fact]
    public void ResetLetsEveryLineGoAndKeepsTheLatch()
    {
        var (board, card) = Make();
        Put(board, 0xE00D, 0x1234);
        Put(board, 0xE009, 0xFFFF);
        board.Reset();
        Assert.Equal((0, 0, 0x1234), (card.Direction, card.Lines, card.Latch));
    }
}
