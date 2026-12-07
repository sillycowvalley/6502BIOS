using System.Text;
using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests.V3;

/// <summary>The v3 shell's RX and TX: files by XMODEM-CRC with the IDE's sender and receiver.</summary>
public class XmodemTestsV3
{
    private readonly ITestOutputHelper log;

    public XmodemTestsV3(ITestOutputHelper log) { this.log = log; }

    /// <summary>Bytes 0-255 over and over, then a tail: every byte value, Ctrl-C and XON / XOFF included.</summary>
    private static byte[] Sample(int length) => Enumerable.Range(0, length).Select(i => (byte)(i * 7 + i / 256)).ToArray();

    /// <summary>
    /// Runs the board while a protocol answers what it sends. <paramref name="corrupt"/> may change a
    /// byte the host sends (its index among all sent).
    /// </summary>
    private static void Pump(BiosMachineV3 m, Func<byte, byte[]> onByte, Func<byte[]> onTimeout, Func<bool> running,
        byte[]? first = null, Func<int, byte, byte>? corrupt = null)
    {
        var fromBoard = new Queue<byte>();
        m.Board.Transmitted += fromBoard.Enqueue;
        int sent = 0;
        void Send(byte[] bytes)
        {
            if (bytes.Length == 0) return;
            if (corrupt != null) for (int i = 0; i < bytes.Length; i++) bytes[i] = corrupt(sent + i, bytes[i]);
            sent += bytes.Length;
            m.Board.Receive(bytes);
        }
        if (first != null) Send(first);
        long quiet = 0, end = m.Cycles + 4_000_000_000;
        while (running() && m.Cycles < end)
        {
            m.Run(20_000);
            if (fromBoard.Count == 0)
            {
                quiet += 20_000;
                if (quiet > 40_000_000) { Send(onTimeout()); quiet = 0; }     // 5 s of silence
                continue;
            }
            quiet = 0;
            while (fromBoard.Count > 0 && running()) Send(onByte(fromBoard.Dequeue()));
        }
        m.Board.Transmitted -= fromBoard.Enqueue;
    }

    private string Receive(BiosMachineV3 m, string name, byte[] data, Func<int, byte, byte>? corrupt = null)
    {
        m.Mark();
        m.Type($"RX {name}\r");
        m.WaitFor("XMODEM\n");
        var sender = new XmodemSender(data);
        Pump(m, sender.OnReceived, sender.OnTimeout, () => sender.Running, corrupt: corrupt);
        Assert.True(sender.Done, sender.Error);
        string text = m.WaitFor("> ", 400_000_000);
        log.WriteLine(text);
        return text;
    }

    [Theory]
    [InlineData(1)]
    [InlineData(128)]
    [InlineData(129)]
    [InlineData(1024)]
    [InlineData(3000)]
    [InlineData(40000)]
    public void RxSavesExactlyWhatWasSent(int length)
    {
        var m = new BiosMachineV3();
        byte[] data = Sample(length);
        if (data[^1] == Xmodem.Pad) data[^1] = 0;                  // a file ending in 0x1A cannot be told from padding
        Receive(m, "IN.DAT", data);
        Assert.Equal(data, m.Disk.Read("IN.DAT"));
        Assert.False(m.Disk.Find("IN.DAT")!.IsExecutable);
        m.Disk.Check();
        Assert.Contains("IN.DAT", m.Command("DIR"));
    }

    [Fact]
    public void RxOfAComFileMakesItExecutableAndItRuns()
    {
        var m = new BiosMachineV3();
        Receive(m, "SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image);
        Assert.True(m.Disk.Find("SYSTEST.COM")!.IsExecutable);
        Assert.Matches("^I OK\\n", m.Command("SYSTEST INVALID", 2_000_000_000));
    }

    [Fact]
    public void RxRecoversFromABadBlock()
    {
        var m = new BiosMachineV3();
        byte[] data = Sample(5000);
        Receive(m, "R.DAT", data, (i, b) => i == 1500 ? (byte)(b ^ 0xFF) : b);
        Assert.Equal(data, m.Disk.Read("R.DAT"));
    }

    [Fact]
    public void TxSendsTheFile()
    {
        var m = new BiosMachineV3(boot: false);
        byte[] data = Sample(9000);
        m.Disk.Write("OUT.DAT", data);
        m.Boot();
        m.Mark();
        m.Type("TX OUT.DAT\r");
        m.WaitFor("XMODEM\n");
        var receiver = new XmodemReceiver();
        Pump(m, receiver.OnReceived, receiver.OnTimeout, () => receiver.Running, receiver.Start());
        Assert.True(receiver.Done, receiver.Error);
        Assert.Equal(data, receiver.Data);
        m.WaitFor("> ", 400_000_000);
    }

    [Fact]
    public void ACancelledRxLeavesNoFile()
    {
        var m = new BiosMachineV3();
        m.Mark();
        m.Type("RX GONE.DAT\r");
        m.WaitFor("XMODEM\n");
        var sender = new XmodemSender(Sample(5000));
        int blocks = 0;
        Pump(m, b =>
        {
            if (b == Xmodem.Ack && ++blocks == 2) return new[] { Xmodem.Can, Xmodem.Can };
            return sender.OnReceived(b);
        }, sender.OnTimeout, () => sender.Running && blocks < 2);
        string text = m.WaitFor("> ", 400_000_000);
        Assert.Contains("TRANSFER FAILED", text);
        Assert.Null(m.Disk.Find("GONE.DAT"));
        Assert.Contains("491520 BYTES FREE", m.Command("DIR"));
        m.Disk.Check();
    }

    [Fact]
    public void TheCrcIsXmodems()
    {
        Assert.Equal(0x31C3, Xmodem.Crc(Encoding.ASCII.GetBytes("123456789")));
    }
}
