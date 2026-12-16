using System.Text;

namespace Hopper6502.IdeTests;

/// <summary>The console's line tools, as Reggie Terminal has them: text send, the log, XMODEM.</summary>
public class ConsoleLineTests
{
    [Fact]
    public void AFileGoesAsTypedInChunks()
    {
        Assert.Equal("a\rb\rc\r", Encoding.ASCII.GetString(ConsoleTextSend.AsTyped(Encoding.ASCII.GetBytes("a\r\nb\nc\r"))));
        var send = new ConsoleTextSend("big.txt", new byte[100]);
        Assert.Equal(ConsoleTextSend.Chunk, send.Next().Length);
        Assert.Equal(36, send.Left);
        Assert.Equal(36, send.Next().Length);
        Assert.True(send.Done);
    }

    [Fact]
    public void TheLogTimestampsEachLineWhenAsked()
    {
        var log = new ConsoleLog { Timestamps = true };
        var at = new DateTime(2026, 12, 15, 10, 56, 10, 974);
        log.Add(Encoding.ASCII.GetBytes("one\r\ntw"), at);
        log.Add(Encoding.ASCII.GetBytes("o\n"), at.AddMilliseconds(5));
        Assert.Equal("10:56:10.974  one\r\n10:56:10.974  two\n", Encoding.ASCII.GetString(log.Contents));
        log.Clear();
        log.Timestamps = false;
        log.Add(Encoding.ASCII.GetBytes("\x1B[2J"), at);
        Assert.Equal("\x1B[2J", Encoding.ASCII.GetString(log.Contents));
    }

    [Fact]
    public void XmodemGoesBothWays()
    {
        var data = Encoding.ASCII.GetBytes(string.Concat(Enumerable.Repeat("Hopper 6502\r\n", 30)));
        var now = DateTime.Now;
        var send = ConsoleXmodem.Send("a.txt", data, now);
        var (receive, start) = ConsoleXmodem.Receive("a.txt", now);
        var toSender = new Queue<byte>(start);
        var toReceiver = new Queue<byte>();
        for (int i = 0; i < 100_000 && (send.Running || receive.Running); i++)
        {
            if (toSender.Count > 0) foreach (byte b in send.OnReceived(toSender.Dequeue(), now)) toReceiver.Enqueue(b);
            if (toReceiver.Count > 0) foreach (byte b in receive.OnReceived(toReceiver.Dequeue(), now)) toSender.Enqueue(b);
        }
        Assert.True(send.Done && receive.Done);
        Assert.Equal(data, receive.Received.Take(data.Length));
        Assert.StartsWith("XMODEM: a.txt, 390 bytes sent", send.Progress);
        Assert.Equal(new byte[] { 0x18, 0x18 }, ConsoleXmodem.Send("b", data, now).Cancel());
    }
}
