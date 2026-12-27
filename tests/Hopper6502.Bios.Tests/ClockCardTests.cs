using System.Text.RegularExpressions;
using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>date and rtctest (Applets/Commands) on the v3 board with the clock card in a slot.</summary>
public class ClockCardTests
{
    private readonly ITestOutputHelper log;

    public ClockCardTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Machine(Func<HopperBoard, RtcCard>? card = null, bool v3 = true, long clockHz = HopperSbcV2.FastClockHz)
    {
        var m = new BiosMachine(boot: false, clockHz: clockHz, slots: v3 ? new CardSlots() : null);
        if (card != null) m.Sbc.Slots!.Cards.Add(card(m.Sbc));
        foreach (string name in new[] { "date", "rtctest" }) m.Disk.Write("bin/" + name, Builds.Applet($"Commands/{name}.asm").Image, true);
        m.Boot();
        return m;
    }

    private static RtcCard CardOf(BiosMachine m) => (RtcCard)m.Sbc.Slots!.Cards.Single();

    private string Run(BiosMachine m, string line)
    {
        string text = m.Command(line, 400_000_000);
        log.WriteLine($"$ {line}\n{text}");
        return text;
    }

    private const string Usage = "usage: date [yymmddhhmm[.ss]]\n";

    [Fact]
    public void DatePrintsTheCardsTime()
    {
        var m = Machine(b => new RtcCard(b, new DateTime(2026, 12, 27, 17, 45, 0)));
        Assert.Matches(@"^Sun Dec 27 17:45:0\d 2026\n$", Run(m, "date"));
        Assert.Equal(0, CardOf(m).Crowded);
    }

    /// <summary>Every step of a set names a real date, whatever the date before, and the weekday is right.</summary>
    [Fact]
    public void DateSetsTheCard()
    {
        var m = Machine(b => new RtcCard(b));                   // a new chip, never set
        Assert.Equal("date: the clock is not set\n", Run(m, "date"));
        foreach (string when in new[]
        {
            "2024-01-31 00:00:00", "2024-02-29 23:59:30", "2025-12-31 12:00:00", "2025-02-28 09:08:07", "2027-03-31 10:20:30",
            "2028-02-01 01:01:01", "2000-01-01 00:00:00", "2000-02-29 00:00:00", "2099-12-31 23:00:00", "2026-10-05 05:06:00",
        })
        {
            var t = DateTime.Parse(when, System.Globalization.CultureInfo.InvariantCulture);
            string text = Run(m, $"date {t:yyMMddHHmm}.{t:ss}");
            Assert.Equal(t.ToString("ddd MMM ", System.Globalization.CultureInfo.InvariantCulture) + $"{t.Day,2} {t:HH:mm:ss} {t.Year}\n", text);
            Assert.Equal((int)t.DayOfWeek + 1, CardOf(m).Peek(6));
        }
        Assert.Matches(@"^Mon Oct  5 05:06:0\d 2026\n$", Run(m, "date"));
        Assert.Equal(0, CardOf(m).Invalid);
        Assert.Equal(0, CardOf(m).Crowded);
    }

    [Fact]
    public void TheSecondsAreOptional()
    {
        var m = Machine(b => new RtcCard(b, new DateTime(2026, 1, 1)));
        Assert.Matches(@"^Sun Dec 27 17:45:00 2026\n$", Run(m, "date 2612271745"));
    }

    [Theory]
    [InlineData("261227174")]
    [InlineData("26122717450")]
    [InlineData("2612271745.")]
    [InlineData("2612271745.60")]
    [InlineData("2612271745.001")]
    [InlineData("2612271760")]
    [InlineData("2612272400")]
    [InlineData("2613010000")]
    [InlineData("2600010000")]
    [InlineData("2601000000")]
    [InlineData("2602290000")]
    [InlineData("2604310000")]
    [InlineData("26a2271745")]
    [InlineData("2612271745 x")]
    public void DateRefusesWhatIsNoTime(string argument)
    {
        var start = new DateTime(2026, 1, 1);
        var m = Machine(b => new RtcCard(b, start));
        Assert.Equal(Usage, Run(m, "date " + argument));
        Assert.Equal(start, CardOf(m).Time.Date);
    }

    [Fact]
    public void WithoutACardBothSaySo()
    {
        foreach (bool v3 in new[] { false, true })
        {
            var m = Machine(v3: v3);
            Assert.Equal("date: no clock card, or its battery is flat\n", Run(m, "date"));
            Assert.Equal("date: no clock card, or its battery is flat\n", Run(m, "date 2612271745"));
            string text = Run(m, "rtctest");
            if (v3) Assert.Contains("1 register D reads 0000 FAIL\n  no card answers\n", text);
            Assert.EndsWith("rtctest: the chip does not answer; the other tests are skipped\n", text);
        }
    }

    /// <summary>On the v2 board the window is RAM the BIOS never fills: whatever it holds is not a clock.</summary>
    [Fact]
    public void AByteThatHolds80IsNotACard()
    {
        var m = Machine(v3: false);
        m.Sbc.LoadRam(new byte[] { 0x80 }, 0xE00B);
        m.Sbc.LoadRam(new byte[] { 0x00 }, 0xE008);
        Assert.Equal("date: no clock card, or its battery is flat\n", Run(m, "date"));
        Assert.EndsWith("the other tests are skipped\n", Run(m, "rtctest"));
    }

    [Theory]
    [InlineData(HopperSbcV2.FastClockHz)]
    [InlineData(HopperSbcV2.SlowPartsClockHz)]
    [InlineData(HopperSbcV2.BringUpClockHz)]
    public void RtctestPassesAGoodCard(long clockHz)
    {
        var m = Machine(b => new RtcCard(b), clockHz: clockHz);
        string text = Run(m, "rtctest");
        Assert.Equal(9, Regex.Matches(text, " ok\n").Count);
        Assert.Matches(@"seconds: (2999|3000|3001) ms ok\n", text);
        Assert.EndsWith("The clock is left not set: set it with date.\nrtctest: all passed\n", text);
        Assert.Equal(0, CardOf(m).Crowded);
        Assert.Equal(0, CardOf(m).Invalid);
        Assert.Equal("date: the clock is not set\n", Run(m, "date"));
        Assert.Contains("2026\n", Run(m, "date 2612271745"));
    }

    [Fact]
    public void RtctestNamesAFlatCell()
    {
        var m = Machine(b => new RtcCard(b) { CellGood = false });
        string text = Run(m, "rtctest");
        Assert.Contains("1 register D reads 0000 FAIL\n  the battery is flat, missing or in backwards\n2 ", text);
        Assert.Equal(8, Regex.Matches(text, " ok\n").Count);
        Assert.EndsWith("rtctest: some tests failed\n", text);
    }

    [Fact]
    public void RtctestNamesASilentChip()
    {
        var m = Machine(b => new RtcCard(b) { ChipFitted = false });
        Assert.Contains("1 register D reads 00FF FAIL\n  the card answers, but its DS12885 does not\n", Run(m, "rtctest"));
    }

    /// <summary>A clock card with faults between the CPU and the chip.</summary>
    private sealed class FaultyCard : ISlotCard
    {
        private readonly RtcCard card;

        public FaultyCard(RtcCard card) { this.card = card; }

        public ushort StuckHigh { get; init; }

        public bool DeadIndexBit { get; init; }

        public bool Answers(ushort address) => card.Answers(address);

        public ushort Read(ushort address) => (ushort)(card.Read(address) | StuckHigh);

        public void Write(ushort address, ushort value) =>
            card.Write(address, DeadIndexBit && address == RtcCard.IndexWord ? (ushort)(value & ~0x40) : value);

        public void Reset() { }
    }

    private string RunFaulty(Func<RtcCard, FaultyCard> fault)
    {
        var m = Machine();
        m.Sbc.Slots!.Cards.Add(fault(new RtcCard(m.Sbc)));
        return Run(m, "rtctest");
    }

    [Fact]
    public void RtctestFindsAStuckBit()
    {
        string text = RunFaulty(c => new FaultyCard(c) { StuckHigh = 0x0001 });
        Assert.Contains("1 register D reads 0081 FAIL\n", text);
        Assert.DoesNotContain("all passed", text);
    }

    [Fact]
    public void RtctestFindsADeadIndexBit()
    {
        string text = RunFaulty(c => new FaultyCard(c) { DeadIndexBit = true });
        Assert.Matches(@"complement\n  register 14 should read 0E, reads 4E\n.*\n.*\n.* FAIL\n3 ", text);
        Assert.EndsWith("rtctest: some tests failed\n", text);
    }

    [Fact]
    public void RtctestFindsAHighByteThatIsNotZero()
    {
        string text = RunFaulty(c => new FaultyCard(c) { StuckHigh = 0x0100 });
        Assert.Contains("1 register D reads 0180 FAIL\n", text);
        Assert.Contains("  and the high byte was not 0 in some reads\n", text);
    }
}
