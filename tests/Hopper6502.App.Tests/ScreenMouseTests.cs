using Hopper6502.Emu;

namespace Hopper6502.IdeTests;

/// <summary>The PC's mouse over the Screen window as the card's mouse (Core/ScreenMouse.cs).</summary>
public class ScreenMouseTests
{
    private readonly HopperSbcV2 board = new(HopperSbcV2.FastClockHz, slots: new CardSlots());
    private readonly InputCard card;
    private readonly ScreenMouse mouse = new();

    public ScreenMouseTests()
    {
        board.LoadRom(Enumerable.Repeat((byte)0xEA, HopperSbcV2.RomSize).ToArray(), 0xE000);
        board.Reset();
        card = new InputCard(board);
        board.Slots!.Cards.Add(card);
        foreach (var (register, value) in new[] { (3, 0x80), (0, 1), (1, 0), (3, 3), (2, 0x87) })
            card.Write((ushort)(InputCard.BaseWord + register), (ushort)value);
    }

    /// <summary>What a program makes of the reports sent: its pointer, from a place, and its buttons at each.</summary>
    private List<(int X, int Y, int Buttons, int Wheel)> Program(int x, int y)
    {
        var places = new List<(int, int, int, int)>();
        var bytes = new List<byte>();
        for (int i = 0; i < 100 && (i < 2 || card.Pending > 0); i++)
        {
            board.RunCycles(board.ClockHz / 200);
            while ((card.Read(InputCard.BaseWord + 5) & 1) != 0) bytes.Add((byte)card.Read(InputCard.BaseWord));
        }
        foreach (byte[] report in bytes.Chunk(7))
        {
            x = Math.Clamp(x + (sbyte)report[4], 0, 639);
            y = Math.Clamp(y + (sbyte)report[5], 0, 479);
            places.Add((x, y, report[3], (sbyte)report[6]));
        }
        return places;
    }

    [Fact]
    public void ThePointerGoesToTheDotWhereverItWas()
    {
        mouse.Program(1);
        mouse.Point(500, 20);
        mouse.Send(card);
        Assert.Equal((500, 20, 0, 0), Program(320, 240)[^1]);
        mouse.Point(502, 21);                                   // from there only by how far it moved
        mouse.Send(card);
        Assert.Equal(new[] { (502, 21, 0, 0) }, Program(500, 20));
        mouse.Program(2);                                       // another program begins from the middle
        mouse.Point(503, 21);
        mouse.Send(card);
        Assert.Equal((503, 21, 0, 0), Program(320, 240)[^1]);
        mouse.Send(card);                                       // nothing new
        Assert.Empty(Program(0, 0));
    }

    [Fact]
    public void MovesWaitForTheCardAndButtonsDoNot()
    {
        mouse.Point(0, 0);
        mouse.Send(card);
        Program(0, 0);
        mouse.Point(10, 0);
        mouse.Send(card);
        mouse.Point(20, 0);
        mouse.Send(card);                                       // one is still to go: this waits
        mouse.Point(30, 5);
        mouse.Button(card, 1, true);
        mouse.Wheel(card, -1);
        mouse.Release(card);
        mouse.Release(card);
        Assert.Equal(new[] { (10, 0, 0, 0), (30, 5, 0, 0), (30, 5, 2, 0), (30, 5, 2, -1), (30, 5, 0, 0) }, Program(0, 0));
    }

    /// <summary>With a button down the pointer never goes by the corner: a program would draw its way there.</summary>
    [Fact]
    public void AButtonDownKeepsThePointerWhereItIs()
    {
        mouse.Point(100, 100);
        mouse.Button(card, 0, true);
        Assert.Equal((100, 100, 1, 0), Program(0, 0)[^1]);
        mouse.Program(2);
        mouse.Point(110, 100);
        mouse.Send(card);
        Assert.Equal(new[] { (110, 100, 1, 0) }, Program(100, 100));
    }
}
