using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

public class AciaTests
{
    private static Acia6850 MakeInitialised(int cyclesPerByte = 0)
    {
        var acia = new Acia6850 { CyclesPerByte = cyclesPerByte };
        acia.Write(0, 0x03); // master reset, as the BIOS does
        acia.Write(0, 0x96); // 8-N-1, /64, receive interrupt enabled
        return acia;
    }

    [Fact]
    public void TransmitIsImmediate()
    {
        var acia = MakeInitialised();
        var sent = new List<byte>();
        acia.Transmitted += sent.Add;
        Assert.Equal(Acia6850.StatusTdre, acia.Status & Acia6850.StatusTdre);
        acia.Write(1, (byte)'A');
        Assert.Equal(new[] { (byte)'A' }, sent);
        Assert.Equal(Acia6850.StatusTdre, acia.Status & Acia6850.StatusTdre);
        Assert.False(acia.Irq); // no transmit interrupt selected
    }

    [Fact]
    public void ReceiveRaisesIrqUntilDataIsRead()
    {
        var acia = MakeInitialised();
        acia.Receive((byte)'x');
        acia.Receive((byte)'y');
        Assert.False(acia.Irq);
        acia.Tick(1);
        Assert.True(acia.Irq);
        Assert.Equal(Acia6850.StatusIrq | Acia6850.StatusTdre | Acia6850.StatusRdrf, acia.Status);
        Assert.Equal((byte)'x', acia.Read(1));
        Assert.False(acia.Irq);
        Assert.Equal(Acia6850.StatusTdre, acia.Status);
        acia.Tick(1);
        Assert.Equal((byte)'y', acia.Read(1));
        acia.Tick(1);
        Assert.False(acia.Irq);
    }

    [Fact]
    public void NextByteWaitsForReadAndByteTime()
    {
        var acia = MakeInitialised(cyclesPerByte: 1389);
        acia.Receive(new byte[] { 1, 2 });
        acia.Tick(1389);
        Assert.Equal(1, acia.Read(1));
        acia.Tick(1000);
        Assert.Equal(0, acia.Status & Acia6850.StatusRdrf);
        acia.Tick(389);
        Assert.Equal(Acia6850.StatusRdrf, acia.Status & Acia6850.StatusRdrf);
        Assert.Equal(2, acia.Read(1));
    }

    [Fact]
    public void UnreadByteHoldsBackTheQueue()
    {
        var acia = MakeInitialised();
        acia.Receive(new byte[] { 1, 2, 3 });
        acia.Tick(100_000);
        Assert.Equal(3, acia.PendingCount);
        Assert.Equal(1, acia.Read(1));
    }

    [Fact]
    public void MasterResetAndNoInterruptWhenDisabled()
    {
        var acia = new Acia6850();
        acia.Receive(7);
        acia.Tick(10);
        Assert.Equal(0, acia.Status); // still in master reset after power-up
        acia.Write(0, 0x16); // no receive interrupt
        acia.Tick(1);
        Assert.Equal(Acia6850.StatusRdrf | Acia6850.StatusTdre, acia.Status);
        Assert.False(acia.Irq);
    }

    [Fact]
    public void XoffPausesInputUntilXon()
    {
        var acia = MakeInitialised();
        acia.Receive(new byte[] { 1, 2 });
        acia.Write(1, Acia6850.Xoff);
        acia.Tick(10);
        Assert.False(acia.Irq);
        acia.Write(1, Acia6850.Xon);
        acia.Tick(10);
        Assert.True(acia.Irq);
    }

    [Fact]
    public void ReceiveIsThreadSafe()
    {
        var acia = MakeInitialised();
        Parallel.For(0, 4, _ =>
        {
            for (int i = 0; i < 1000; i++) acia.Receive((byte)i);
        });
        int received = 0;
        for (int i = 0; i < 5000 && acia.PendingCount > 0; i++)
        {
            acia.Tick(1);
            if ((acia.Status & Acia6850.StatusRdrf) != 0)
            {
                acia.Read(1);
                received++;
            }
        }
        Assert.Equal(4000, received);
    }
}
