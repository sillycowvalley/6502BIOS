using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

public class ViaTests
{
    [Fact]
    public void Timer1FreeRunSetsFlagEveryLatchPlusTwoCycles()
    {
        var via = new Via65C22();
        via.Write(Via65C22.Acr, 0x40);
        via.Write(Via65C22.Ier, 0xC0);
        via.Write(Via65C22.T1CL, 0x0A);
        via.Write(Via65C22.T1CH, 0x00); // latch = counter = 10

        via.Tick(10); // first flag after N + 1 cycles
        Assert.False(via.Irq);
        via.Tick(1);
        Assert.True(via.Irq);
        Assert.Equal(0xC0, via.Read(Via65C22.Ifr));

        via.Read(Via65C22.T1CL); // clears the flag
        Assert.False(via.Irq);
        Assert.Equal(0x00, via.Read(Via65C22.Ifr));

        via.Tick(11);
        Assert.False(via.Irq);
        via.Tick(1);
        Assert.True(via.Irq); // free-run: again after another 12 cycles
    }

    [Fact]
    public void Timer1OneShotFiresOnce()
    {
        var via = new Via65C22();
        via.Write(Via65C22.Ier, 0xC0);
        via.Write(Via65C22.T1CL, 0x05);
        via.Write(Via65C22.T1CH, 0x00);
        via.Tick(7);
        Assert.True(via.Irq);
        via.Read(Via65C22.T1CL);
        via.Tick(0x30000);
        Assert.False(via.Irq);

        via.Write(Via65C22.T1CH, 0x00); // re-arm from the latches
        via.Tick(7);
        Assert.True(via.Irq);
        via.Write(Via65C22.T1CH, 0x00); // writing T1CH clears the flag
        Assert.False(via.Irq);
    }

    [Fact]
    public void FlagWithoutEnableDoesNotInterrupt()
    {
        var via = new Via65C22();
        via.Write(Via65C22.T1CL, 0x01);
        via.Write(Via65C22.T1CH, 0x00);
        via.Tick(5);
        Assert.False(via.Irq);
        Assert.Equal(0x40, via.Read(Via65C22.Ifr)); // flag set, bit 7 clear
        via.Write(Via65C22.Ier, 0xC0);
        Assert.Equal(0xC0, via.Read(Via65C22.Ifr));
        via.Write(Via65C22.Ifr, 0x40); // writing 1 clears
        Assert.Equal(0x00, via.Read(Via65C22.Ifr));
    }

    [Fact]
    public void InterruptEnableSetAndClear()
    {
        var via = new Via65C22();
        via.Write(Via65C22.Ier, 0xE0);
        Assert.Equal(0xE0, via.Read(Via65C22.Ier));
        via.Write(Via65C22.Ier, 0x20);
        Assert.Equal(0xC0, via.Read(Via65C22.Ier));
        via.Write(Via65C22.Ier, 0x00); // clears nothing
        Assert.Equal(0xC0, via.Read(Via65C22.Ier));
    }

    [Fact]
    public void Timer2OneShot()
    {
        var via = new Via65C22();
        via.Write(Via65C22.Ier, 0xA0);
        via.Write(Via65C22.T2CL, 0x03);
        via.Write(Via65C22.T2CH, 0x00);
        via.Tick(4);
        Assert.True(via.Irq);
        via.Read(Via65C22.T2CL);
        Assert.False(via.Irq);
        via.Tick(0x20000);
        Assert.False(via.Irq);
    }

    [Fact]
    public void LatchesReadBack()
    {
        var via = new Via65C22();
        via.Write(Via65C22.T1LL, 0x34);
        via.Write(Via65C22.T1LH, 0x12);
        Assert.Equal(0x34, via.Read(Via65C22.T1LL));
        Assert.Equal(0x12, via.Read(Via65C22.T1LH));
    }

    [Fact]
    public void PortsAreOpenCollectorFriendly()
    {
        var via = new Via65C22();
        Assert.Equal(0xFF, via.Read(Via65C22.PortA)); // pull-ups
        via.Write(Via65C22.DdrA, 0x0F);
        via.Write(Via65C22.PortA, 0x05);
        Assert.Equal(0x0A, via.A.DrivenLow);
        Assert.Equal(0xF5, via.A.Pins);
        via.A.ExternalLow = 0x80;
        Assert.Equal(0x75, via.Read(Via65C22.PortA)); // outputs read OR, inputs read pins
        int changes = 0;
        via.B.Changed += () => changes++;
        via.Write(Via65C22.DdrB, 0x01);
        via.Write(Via65C22.PortB, 0x00);
        Assert.Equal(2, changes);
        Assert.Equal(0xFE, via.B.Pins);
    }

    [Theory]
    [InlineData(0x40, 0x00)]    // T1 free-running, T2 one-shot
    [InlineData(0x00, 0x00)]    // T1 one-shot
    [InlineData(0xC0, 0x20)]    // T1 free-running on PB7, T2 counting pulses (stopped)
    public void BulkTicksBeforeTheNextEventMatchSingleCycles(byte auxiliary, byte timer2Mode)
    {
        Via65C22 Make()
        {
            var via = new Via65C22();
            via.Write(Via65C22.Acr, (byte)(auxiliary | timer2Mode));
            via.Write(Via65C22.Ier, 0xE0);
            via.Write(Via65C22.T1CL, 0x34);
            via.Write(Via65C22.T1CH, 0x12);
            via.Write(Via65C22.T2CL, 0x00);
            via.Write(Via65C22.T2CH, 0x30);
            return via;
        }
        Via65C22 bulk = Make(), single = Make();
        for (int round = 0; round < 40; round++)
        {
            long next = bulk.CyclesToNextEvent;
            Assert.True(next > 0);
            int run = (int)Math.Min(next - 1, 50_000);
            bulk.Tick(run);
            for (int i = 0; i < run; i++) single.Tick(1);
            Assert.Equal((single.Timer1Counter, single.Timer2Counter, single.Irq, single.Read(Via65C22.Ifr)),
                         (bulk.Timer1Counter, bulk.Timer2Counter, bulk.Irq, bulk.Read(Via65C22.Ifr)));
            bulk.Tick(3);                                   // across the event, the slow way
            single.Tick(1); single.Tick(1); single.Tick(1);
            if (round % 3 == 0) { bulk.Read(Via65C22.T1CL); single.Read(Via65C22.T1CL); }
        }
    }
}
