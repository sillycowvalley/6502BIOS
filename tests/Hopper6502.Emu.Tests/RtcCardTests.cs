using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The real-time clock card's model (TTLSim's RTC_Card.md, as Ida models it).</summary>
public class RtcCardTests
{
    private const byte RegA = 10, RegB = 11;

    /// <summary>A board whose CPU only counts (NOPs), with a clock card.</summary>
    private static (HopperSbcV2 Board, RtcCard Card) Make(DateTime? start = null, long clockHz = HopperSbcV2.FastClockHz)
    {
        var board = new HopperSbcV2(clockHz, slots: new CardSlots());
        var rom = new byte[HopperSbcV2.RomSize];
        new byte[] { 0x4C, 0x20, 0xE0 }.CopyTo(rom, 0x20);      // JMP $E020
        rom[0x1FFC] = 0x20;
        rom[0x1FFD] = 0xE0;
        board.LoadRom(rom, 0xE000);
        board.Reset();
        var card = start is { } s ? new RtcCard(board, s) : new RtcCard(board);
        board.Slots!.Cards.Add(card);
        return (board, card);
    }

    private static void Run(HopperSbcV2 board, double seconds) => board.RunCycles((long)(seconds * board.ClockHz));

    private static byte Get(HopperSbcV2 board, RtcCard card, byte register)
    {
        card.Write(RtcCard.IndexWord, register);
        Run(board, 3e-6);
        ushort word = card.Read(RtcCard.DataWord);
        Assert.Equal(0, word >> 8);
        return (byte)word;
    }

    private static void Put(HopperSbcV2 board, RtcCard card, byte register, byte value)
    {
        card.Write(RtcCard.IndexWord, register);
        Run(board, 3e-6);
        card.Write(RtcCard.DataWord, value);
        Run(board, 3e-6);
    }

    [Theory]
    [InlineData("2027-12-31 23:59:58", 3, "2028-01-01 00:00:01")]
    [InlineData("2028-02-28 23:59:59", 1, "2028-02-29 00:00:00")]
    [InlineData("2027-02-28 23:59:59", 1, "2027-03-01 00:00:00")]
    [InlineData("2099-12-31 23:59:59", 1, "2000-01-01 00:00:00")]
    public void TimeRunsWithTheBoardsClock(string from, int seconds, string to)
    {
        foreach (long hz in new[] { HopperSbcV2.FastClockHz, HopperSbcV2.BringUpClockHz })
        {
            var (board, card) = Make(DateTime.Parse(from), hz);
            Run(board, seconds + 0.001);
            Assert.Equal(DateTime.Parse(to), card.Time);
        }
    }

    [Fact]
    public void TheDayOfTheWeekTurnsAtMidnight()
    {
        var (board, card) = Make(new DateTime(2026, 12, 26, 23, 59, 59));
        Assert.Equal(7, Get(board, card, 6));                   // Saturday
        Run(board, 1);
        Assert.Equal(1, Get(board, card, 6));                   // Sunday
    }

    [Fact]
    public void AWriteLeavesTheLatchAndTheNumberNamed()
    {
        var (board, card) = Make(new DateTime(2026, 1, 1));
        Put(board, card, 20, 0x33);
        Assert.Equal(0x33, Get(board, card, 20));
        card.Write(RtcCard.DataWord, 0xA5CC);
        Run(board, 3e-6);
        Assert.Equal(0x33, card.Read(RtcCard.DataWord));
        Assert.Equal(0xCC, card.Peek(20));
        Assert.Equal(0, card.Crowded);
    }

    [Fact]
    public void AnAccessTooSoonAfterAWriteIsCounted()
    {
        var (board, card) = Make(new DateTime(2026, 1, 1));
        card.Write(RtcCard.IndexWord, 0);
        Run(board, 2e-6);
        card.Read(RtcCard.DataWord);
        Assert.Equal(1, card.Crowded);
        Run(board, 1e-6);
        card.Read(RtcCard.DataWord);                            // reads do not start the wait again
        card.Read(RtcCard.DataWord);
        Assert.Equal(1, card.Crowded);
    }

    [Fact]
    public void SetHoldsTheCopyAndTheTimeWrittenTakesOver()
    {
        var (board, card) = Make(new DateTime(2026, 6, 15, 10, 0, 0));
        Put(board, card, RegB, 0x86);
        Run(board, 2);
        Assert.Equal(0, Get(board, card, 0));
        Put(board, card, RegB, 0x06);                           // nothing written: the chip's own ran on
        Assert.Equal(2, Get(board, card, 0));
        Put(board, card, RegB, 0x86);
        Put(board, card, 4, 22);
        Put(board, card, RegB, 0x06);
        Assert.Equal(22, card.Time.Hour);
        Assert.Equal(0, card.Invalid);
        Put(board, card, 8, 2);
        Put(board, card, 7, 30);                                // 30 February
        Assert.Equal(1, card.Invalid);
    }

    [Fact]
    public void BcdAndTwelveHours()
    {
        var (board, card) = Make(new DateTime(2026, 12, 27, 17, 45, 38));
        Put(board, card, RegB, 0x00);
        Assert.Equal(0x38, Get(board, card, 0));
        Assert.Equal(0x85, Get(board, card, 4));                // 5 pm
        Assert.Equal(0x12, Get(board, card, 8));
        Put(board, card, 4, 0x12);                              // 12 am
        Assert.Equal(0, card.Time.Hour);
        Put(board, card, 4, 0x92);                              // 12 pm
        Assert.Equal(12, card.Time.Hour);
    }

    [Fact]
    public void UipWarnsBeforeEachUpdate()
    {
        var (board, card) = Make(new DateTime(2026, 1, 1));
        Run(board, 0.9995);
        Assert.Equal(0x20, card.Peek(RegA));
        Run(board, 0.0004);
        Assert.Equal(0xA0, card.Peek(RegA));
        Run(board, 0.0002);
        Assert.Equal(0x20, card.Peek(RegA));
    }

    [Fact]
    public void ANewChipStandsUntilItsOscillatorStarts()
    {
        var (board, card) = Make();
        DateTime stood = card.Time;
        Run(board, 1.2);
        Assert.Equal(stood, card.Time);
        Put(board, card, RegA, 0x20);
        Run(board, 0.4);
        Assert.Equal(stood, card.Time);
        Run(board, 0.2);                                        // the first second ends after 500 ms
        Assert.Equal(stood.AddSeconds(1), card.Time);
    }
}
