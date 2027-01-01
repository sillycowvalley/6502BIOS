using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>soak (Applets/Commands): a good board passes, every kind of fault put into it is found and named, and no file is touched.</summary>
public class SoakTests
{
    private const int Volume = 65535 * 512;     // the file system's part of the card

    private readonly ITestOutputHelper log;

    public SoakTests(ITestOutputHelper log) { this.log = log; }

    private static BiosMachine Machine(int sectors = 131072, long clockHz = HopperSbcV2.FastClockHz, bool v3 = false)
    {
        var m = new BiosMachine(boot: false, clockHz: clockHz, cardSectors: sectors, slots: v3 ? new CardSlots() : null);
        m.Disk.Write("bin/soak", Builds.Applet("Commands/soak.asm").Image, true);
        m.Boot();
        return m;
    }

    /// <summary>Starts soak, waits for a test of a pass to begin, lets <paramref name="harm"/> act, and returns all of the output.</summary>
    private string With(BiosMachine m, string line, string at, Action<BiosMachine> harm)
    {
        m.Mark();
        m.Type(line + "\r");
        m.WaitFor("soak: ");
        string text = m.WaitFor(at);
        harm(m);
        text += m.WaitFor("$ ", 1_000_000_000);
        log.WriteLine(text.Replace("\r", "\n"));
        return text;
    }

    private static void Until(BiosMachine m, Func<bool> done, int step = 1)
    {
        long end = m.Cycles + 100_000_000;
        while (!done())
        {
            Assert.True(m.Cycles < end, "it never came");
            m.Run(step);
        }
    }

    [Theory]
    [InlineData(HopperSbcV2.FastClockHz, false)]
    [InlineData(HopperSbcV2.OverclockHz, false)]
    [InlineData(HopperSbcV2.BringUpClockHz, false)]
    [InlineData(HopperSbcV2.FastClockHz, true)]
    public void AGoodBoardPassesAndNoFileIsTouched(long clockHz, bool v3)
    {
        var m = Machine(clockHz: clockHz, v3: v3);
        byte[] before = m.Sbc.Card.Image[..Volume];
        long start = m.Cycles;
        string text = m.Command("soak 2", 1_000_000_000);
        log.WriteLine($"{(m.Cycles - start) / (double)clockHz:F2} s\n{text.Replace("\r", "\n")}");
        Assert.Contains("card: sectors 65536 to 67583 are written, past the file system\n", text);
        Assert.Matches("soak: passes 2, 0:00:0[2-9], no faults\n$", text);
        Assert.Equal(64, m.Sbc.Card.SectorsWritten);
        Assert.True(before.AsSpan().SequenceEqual(m.Sbc.Card.Image.AsSpan(0, Volume)));
        Assert.Equal(0, m.Sbc.PeekRam(0x0642));                    // the exit status
        Assert.Equal("soak: passes 1", m.Command("soak -r 1", 1_000_000_000).Split('\n')[^2][..14]);    // the keyboard still works
        Assert.Equal(64, m.Sbc.Card.SectorsWritten);               // -r writes nothing
    }

    [Fact]
    public void ACardWithNoRoomPastTheFileSystemIsOnlyRead()
    {
        var m = Machine(sectors: 67583);                           // one too few
        string text = m.Command("soak 1", 1_000_000_000);
        Assert.Contains("card: only read, it has no room past the file system\n", text);
        Assert.EndsWith("no faults\n", text);
        Assert.Equal(0, m.Sbc.Card.SectorsWritten);
    }

    [Theory]
    [InlineData(" ")]
    [InlineData("\x03")]
    public void AKeyStopsIt(string key)
    {
        var m = Machine();
        string text = With(m, "soak", "pass 2  ", b => b.Type(key));
        Assert.Contains("soak: passes 1, 0:00:0", text);
        Assert.Equal(0, m.Board.Via.A.Output & 1);                 // the LED is off
    }

    [Theory]
    [InlineData("soak x")]
    [InlineData("soak 0")]
    [InlineData("soak 65536")]
    [InlineData("soak -w")]
    public void WhatItDoesNotKnowGetsItsUsage(string line) =>
        Assert.Equal("usage: soak [-r] [passes]\n", Machine().Command(line));

    [Fact]
    public void AWrongSumIsFound()
    {
        // one bit of one of the sum's bytes, once, while it is being worked out in the copies
        string text = With(Machine(), "soak 1", "cpu   ", b =>
        {
            Until(b, () => b.Sbc.Cpu.PC >= 0x2000 && b.Sbc.Cpu.PC < 0xE000);
            b.Run(3000);                                           // past its start
            b.Sbc.Poke(0xB2, (byte)(b.Sbc.PeekRam(0xB2) ^ 0x10));
        });
        Assert.Matches("\ncpu: wrong answer, run at [0-9A-F]{2}00\n", text);
        Assert.EndsWith("faults: cpu 1\n/ $ ", text);
    }

    [Theory]
    [InlineData(0x7123)]
    [InlineData(0xC456)]
    public void ABitThatChangesInRamIsFound(int address)
    {
        string text = With(Machine(), "soak -r 1", "ram   ", b =>
        {
            byte old = b.Sbc.PeekRam((ushort)address);
            Until(b, () => b.Sbc.PeekRam((ushort)address) != old);                  // the pattern has reached it
            b.Sbc.Poke((ushort)address, (byte)(b.Sbc.PeekRam((ushort)address) ^ 0x01));
        });
        var found = System.Text.RegularExpressions.Regex.Match(text, $"\nram {address:X4}: wrote (..), read (..), then (..)\n");
        Assert.True(found.Success);
        Assert.Equal(1, Convert.ToInt32(found.Groups[1].Value, 16) ^ Convert.ToInt32(found.Groups[2].Value, 16));
        Assert.Equal(found.Groups[2].Value, found.Groups[3].Value);
        Assert.EndsWith("faults: ram 1\n/ $ ", text);
    }

    [Fact]
    public void AFaultEndsTheWriting()
    {
        var m = Machine();
        string text = With(m, "soak 2", "ram   ", b =>
        {
            byte old = b.Sbc.PeekRam(0x8000);
            Until(b, () => b.Sbc.PeekRam(0x8000) != old);
            b.Sbc.Poke(0x8000, (byte)~b.Sbc.PeekRam(0x8000));
        });
        Assert.Contains("\ncard: only read from now on, there was a fault\n", text);
        Assert.Equal(0, m.Sbc.Card.SectorsWritten);
        Assert.Equal(2, m.Sbc.PeekRam(0x0642));                    // Failed
    }

    [Fact]
    public void AChangeInTheBiosIsFoundOnce()
    {
        string text = With(Machine(), "soak 2", "ram   ", b => b.Sbc.Poke(0xE000 + 0x1FF0, (byte)(b.Sbc.PeekRam(0xFFF0) ^ 0x80)));
        Assert.Contains("\nbios: its memory has changed\n", text);
        Assert.EndsWith("faults: bios 1\n/ $ ", text);
    }

    [Fact]
    public void AFileSystemSectorThatChangesIsFoundOnce()
    {
        string text = With(Machine(), "soak -r 2", "pass 2", b => b.Sbc.Card.Image[300 * 512 + 7] ^= 4);
        Assert.Contains("\ncard: sector 300 has changed\n", text);
        Assert.EndsWith("faults: card 1\n/ $ ", text);
    }

    [Fact]
    public void ASectorReadWrongOnceIsFound()
    {
        string text = With(Machine(), "soak -r 2", "pass 2", b =>
        {
            int read = b.Sbc.Card.SectorsRead;
            b.Sbc.Card.Image[20 * 512 + 500] ^= 4;
            Until(b, () => b.Sbc.Card.SectorsRead == read + 21);
            b.Sbc.Card.Image[20 * 512 + 500] ^= 4;
        });
        Assert.Contains("\ncard: sector 20 read wrong, right the second time\n", text);
        Assert.EndsWith("faults: card 1\n/ $ ", text);
    }

    [Theory]
    [InlineData(true, "wrong again")]
    [InlineData(false, "right the second time")]
    public void AWrittenSectorThatReadsBackWrongIsFound(bool stays, string then)
    {
        string text = With(Machine(), "soak 1", "card  ", b =>
        {
            var card = b.Sbc.Card;
            Until(b, () => card.SectorsWritten == 32, 20);
            int read = card.SectorsRead;
            card.Image[65541 * 512 + 259] ^= 0x40;
            if (stays) return;
            Until(b, () => card.SectorsRead == read + 6);
            card.Image[65541 * 512 + 259] ^= 0x40;
        });
        Assert.Matches($"\ncard: sector 65541 byte 259: wrote .., read .., {then}\n", text);
        Assert.EndsWith("faults: card 1\n/ $ ", text);
    }

    [Fact]
    public void ACommandTheCardRefusesIsFound()
    {
        string text = With(Machine(), "soak 1", "card  ", b =>
        {
            Until(b, () => b.Sbc.Card.SectorsWritten == 3, 20);
            b.Sbc.Card.FailNext = 0x10;
        });
        Assert.Contains("\ncard: sector 65539 failed, status 51 error 10\n", text);
        Assert.EndsWith("faults: card 1\n/ $ ", text);
    }

    /// <summary>The number of a sector to write goes wrong on the way to the card, and would be one of the file system's.</summary>
    [Fact]
    public void AWrongSectorNumberIsNeverWritten()
    {
        var m = Machine();
        byte[] before = m.Sbc.Card.Image[..Volume];
        string text = With(m, "soak 1", "card  ", b =>
        {
            Until(b, () => b.Sbc.Card.Lba2 == 1);
            b.Sbc.Card.Write(CompactFlash.RegLba2, 0);
        });
        Assert.Contains("\ncard: sector 65536 its number reads back wrong, left alone\n", text);
        Assert.Equal(0, m.Sbc.Card.SectorsWritten);
        Assert.True(before.AsSpan().SequenceEqual(m.Sbc.Card.Image.AsSpan(0, Volume)));
    }

    [Fact]
    public void ASerialPortThatSendsSomethingElseIsFound()
    {
        string text = With(Machine(), "soak -r 1", "serial", b =>
        {
            Until(b, () => b.Sbc.Uart.Loopback && b.Sbc.Uart.TransmitLevel == 1);
            b.Sbc.Uart.Write(Uart16C550.RegData, 0x5A);            // between two of its bytes
        });
        Assert.Contains("\nserial: sent 02, came back 5A\n", text);
        Assert.EndsWith("faults: serial 1\n/ $ ", text);
    }

    [Fact]
    public void ASerialPortThatReceivesNothingIsFound()
    {
        string text = With(Machine(), "soak -r 1", "serial", b =>
        {
            Until(b, () => b.Sbc.Uart.Loopback);
            b.Sbc.Uart.Write(Uart16C550.RegMcr, 0);
        });
        Assert.Contains("\nserial: sent 00, nothing came back\n", text);
        Assert.EndsWith("faults: serial 1\n/ $ ", text);
    }

    [Fact]
    public void ATimerThatCountsTooFarIsFound()
    {
        string text = With(Machine(), "soak -r 1", "serial", b =>
        {
            int before = 0;                                        // ("timer" is still on the line to the terminal when it starts)
            Until(b, () =>
            {
                int now = b.Sbc.Via.Timer2Counter;
                bool loaded = before is > 0x100 and < 0xFF00 && now > 0xFFC0;
                before = now;
                return loaded;
            });
            b.Sbc.Via.Tick(20);
        });
        Assert.Matches("\ntimer: counted [0-9]+, not [0-9]+\n", text);
        Assert.EndsWith("faults: timer 1\n/ $ ", text);
    }
}
