using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>gpiotest, chase and the BIOS's pins 16 to 31 on the v3 board with the GPIO card in a slot.</summary>
public class GpioCardTests
{
    private readonly ITestOutputHelper log;

    public GpioCardTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>The card with a fault, and every word written to it.</summary>
    private sealed class Watched : ISlotCard
    {
        public GpioCard Card { get; } = new();

        public List<(ushort Address, ushort Value)> Writes { get; } = new();

        /// <summary>Lines shorted to 5 V.</summary>
        public ushort StuckHigh { get; init; }

        /// <summary>Lines whose driver is on whatever the direction word says.</summary>
        public ushort AlwaysDriven { get; init; }

        public bool Answers(ushort address) => Card.Answers(address);

        public ushort Read(ushort address) =>
            address == GpioCard.DataWord ? (ushort)(Card.Lines | StuckHigh | Card.Latch & AlwaysDriven) : Card.Read(address);

        public void Write(ushort address, ushort value)
        {
            Writes.Add((address, value));
            Card.Write(address, value);
        }

        public void Reset() => Card.Reset();
    }

    private static BiosMachine Machine(ISlotCard? card, bool v3 = true, long clockHz = HopperSbcV2.FastClockHz)
    {
        var m = new BiosMachine(boot: false, clockHz: clockHz, slots: v3 ? new CardSlots() : null);
        if (card != null) m.Sbc.Slots!.Cards.Add(card);
        foreach (string name in new[] { "chase", "gpiotest" }) m.Disk.Write("bin/" + name, Builds.Applet($"Commands/{name}.asm").Image, true);
        m.Boot();
        return m;
    }

    private string Run(BiosMachine m, string line)
    {
        string text = m.Command(line, 400_000_000);
        log.WriteLine($"$ {line}\n{text}");
        return text;
    }

    private const string Title = "gpiotest: the GPIO card at E009 and E00D, nothing driving its lines\n";

    [Theory]
    [InlineData(HopperSbcV2.FastClockHz)]
    [InlineData(8_000_000)]
    public void GpiotestPassesAGoodCard(long clockHz)
    {
        var card = new GpioCard();
        Assert.Equal(Title +
            "1 the direction word, a walking 1 and a walking 0 ok\n" +
            "2 the lines as outputs, a walking 1 and a walking 0 ok\n" +
            "3 each line let go falls to 0 ok\n" +
            "4 the BIOS's pins 16 to 31 ok\n" +
            "gpiotest: all passed\n", Run(Machine(card, clockHz: clockHz), "gpiotest"));
        Assert.Equal((0, 0), (card.Direction, card.Latch));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public void GpiotestSaysThereIsNoCard(bool v3)
    {
        Assert.Equal(Title + "1 the direction word, a walking 1 and a walking 0 FAIL, lines 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15\n" +
            "  no card answers; the other tests are skipped\n", Run(Machine(null, v3), "gpiotest"));
    }

    [Fact]
    public void GpiotestNamesALineShortedHigh()
    {
        string text = Run(Machine(new Watched { StuckHigh = 0x0808 }), "gpiotest");
        Assert.Contains("a walking 0 ok\n2 the lines as outputs, a walking 1 and a walking 0 FAIL, lines 3 11\n", text);
        Assert.Contains("falls to 0 FAIL, lines 3 11\n4 the BIOS's pins 16 to 31 FAIL, lines 3 11\ngpiotest: some tests failed\n", text);
    }

    [Fact]
    public void GpiotestNamesADriverThatIsAlwaysOn()
    {
        string text = Run(Machine(new Watched { AlwaysDriven = 0x8000 }), "gpiotest");
        Assert.Contains("2 the lines as outputs, a walking 1 and a walking 0 ok\n3 each line let go falls to 0 FAIL, lines 15\n", text);
    }

    [Fact]
    public void GpiotestShowsTheInputs()
    {
        var card = new GpioCard { Inputs = 0x0100 };
        var m = Machine(card);
        m.Mark();
        m.Type("gpiotest -i\r");
        m.WaitFor("0100\n");
        card.Inputs = 0xA5C3;
        m.WaitFor("A5C3\n");
        card.Inputs = 0;
        m.WaitFor("0000\n");
        m.Type(" ");
        m.WaitFor("$");
        Assert.Equal(0, card.Direction);
        Assert.Equal("usage: gpiotest [-i]\n", Run(m, "gpiotest x"));
    }

    [Fact]
    public void ChaseRunsALampThereAndBack()
    {
        var card = new Watched();
        var m = Machine(card);
        m.Type("chase\r");
        m.WaitFor("stops it\n");
        m.Run(HopperSbcV2.FastClockHz);
        m.Type("q");
        m.WaitFor("$");
        var lamps = card.Writes.Where(w => w.Address == GpioCard.DataWord).Select(w => (int)w.Value).ToList();
        int[] there = Enumerable.Range(0, 16).Select(i => 1 << i).ToArray();
        Assert.Equal(there.Concat(there.Reverse().Skip(1)).Append(2), lamps.Skip(1).Take(32));
        Assert.InRange(lamps.Count, 32, 38);                            // 30 ms each in a second
        Assert.Equal((0, 0), (card.Card.Direction, card.Card.Latch));
    }

    /// <summary>PinWrite before PinMode keeps the level for when the pin becomes an output, whatever the inputs read.</summary>
    [Fact]
    public void TheBiosDrivesOneLineAtATime()
    {
        var card = new GpioCard { Inputs = 0x0042 };
        var m = Machine(card);
        Assert.True(Call(m, 0x50, 31, 1));
        Assert.True(Call(m, 0x50, 17, 0));
        Assert.Equal((0, 0x8000), (card.Direction, card.Latch));
        Assert.True(Call(m, 0x4C, 31, 1));
        Assert.True(Call(m, 0x4C, 16, 1));
        Assert.Equal((0x8001, 0x8042), (card.Direction, card.Lines));
        foreach (int pin in Enumerable.Range(0, 16))
        {
            Assert.True(Call(m, 0x4E, 16 + pin, 0));
            Assert.Equal(card.Lines >> pin & 1, m.Sbc.Cpu.A);
        }
        Assert.True(Call(m, 0x50, 31, 0));
        Assert.True(Call(m, 0x4C, 16, 0));
        Assert.Equal((0x8000, 0x0042), (card.Direction, card.Lines));
        foreach (int id in new[] { 0x4C, 0x4E, 0x50 }) Assert.False(Call(m, id, 32, 1));
        m.Sbc.Reset();
        m.Boot();
        Assert.Equal(0, card.Direction);
        Assert.True(Call(m, 0x4C, 31, 1));
        Assert.Equal((0x8000, 0), (card.Direction, card.Latch));        // no level is left from before the reset
    }

    /// <summary>Makes a BIOS call from a stub at 0x0B00; true: it answered C set. A is the answer.</summary>
    private static bool Call(BiosMachine m, int id, int a, int y)
    {
        byte[] stub = { 0xA9, (byte)a, 0xA0, (byte)y, 0xA2, (byte)id, 0x20, 0x0B, 0x0B, 0x80, 0xFE, 0x6C, 0x22, 0x00 };
        for (int i = 0; i < stub.Length; i++) m.Sbc.Poke((ushort)(0x0B00 + i), stub[i]);
        m.Sbc.Cpu.PC = 0x0B00;
        for (int i = 0; i < 2000 && m.Sbc.Cpu.PC != 0x0B09; i++) m.Sbc.Step();
        Assert.Equal(0x0B09, m.Sbc.Cpu.PC);
        return (m.Sbc.Cpu.P & 1) != 0;
    }
}
