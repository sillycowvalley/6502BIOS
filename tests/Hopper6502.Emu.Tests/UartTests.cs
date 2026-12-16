using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The TL16C550C model: registers, timing from the crystal, FIFOs, interrupts, flow control, loopback.</summary>
public class UartTests
{
    /// <summary>A UART at 14 MHz set up as the v2 BIOS will: 115200 8N1.</summary>
    private static Uart16C550 Configured(long clockHz = 14_000_000, byte fcr = 0x00, byte mcr = 0x02)
    {
        var uart = new Uart16C550(clockHz);
        uart.Write(Uart16C550.RegLcr, 0x80);
        uart.Write(Uart16C550.RegData, 1);
        uart.Write(Uart16C550.RegIer, 0);
        uart.Write(Uart16C550.RegLcr, 0x03);
        uart.Write(Uart16C550.RegFcr, fcr);
        uart.Write(Uart16C550.RegMcr, mcr);
        return uart;
    }

    private static void Run(Uart16C550 uart, long cycles)
    {
        for (long i = 0; i < cycles; i += 4) uart.Tick(4);
    }

    [Fact]
    public void ResetValues()
    {
        var uart = new Uart16C550();
        Assert.Equal(0x60, uart.Read(Uart16C550.RegLsr));          // THRE and TEMT
        Assert.Equal(Uart16C550.IirNone, uart.Read(Uart16C550.RegIir));
        Assert.Equal(0, uart.Read(Uart16C550.RegIer));
        Assert.Equal(0, uart.Read(Uart16C550.RegMcr));
        Assert.Equal(0, uart.Divisor);
        Assert.False(uart.Irq);
    }

    [Fact]
    public void DivisorLatchSetsTheCharacterTime()
    {
        var uart = Configured();
        Assert.Equal(1, uart.Divisor);
        Assert.Equal(115200, uart.BaudRate);
        Assert.Equal(10, uart.BitsPerCharacter);
        Assert.Equal(1215, uart.CyclesPerCharacter);                 // 86.8 us at 14 MHz
        Assert.Equal(694, Configured(8_000_000).CyclesPerCharacter); // and at 8 MHz
        Assert.Equal(0x03, uart.Read(Uart16C550.RegLcr));
        uart.Write(Uart16C550.RegLcr, 0x83);
        Assert.Equal(1, uart.Read(Uart16C550.RegData));              // DLL readable with DLAB
        Assert.Equal(0, uart.Read(Uart16C550.RegIer));               // DLM
    }

    [Fact]
    public void ScratchRegisterKeepsItsValue()
    {
        var uart = new Uart16C550();
        uart.Write(Uart16C550.RegScr, 0x5A);
        Assert.Equal(0x5A, uart.Read(Uart16C550.RegScr));
    }

    [Fact]
    public void TransmitTakesOneCharacterTime()
    {
        var uart = Configured();
        var sent = new List<byte>();
        uart.Transmitted += sent.Add;
        uart.Write(Uart16C550.RegData, (byte)'A');
        Assert.Equal(0, uart.Read(Uart16C550.RegLsr) & 0x60);         // holding register full
        uart.Tick(1);
        Assert.Equal(0x20, uart.Read(Uart16C550.RegLsr) & 0x60);      // moved to the shift register: THRE, not TEMT
        Run(uart, 1200);
        Assert.Empty(sent);
        Run(uart, 20);
        Assert.Equal(new[] { (byte)'A' }, sent);
        Assert.Equal(0x60, uart.Read(Uart16C550.RegLsr) & 0x60);
    }

    [Fact]
    public void WithoutAFifoASecondByteOverwritesTheHoldingRegister()
    {
        var uart = Configured();
        var sent = new List<byte>();
        uart.Transmitted += sent.Add;
        uart.Write(Uart16C550.RegData, 1);
        uart.Write(Uart16C550.RegData, 2);
        Run(uart, 3000);
        Assert.Equal(new byte[] { 2 }, sent);
    }

    [Fact]
    public void TransmitFifoHoldsSixteenBytes()
    {
        var uart = Configured(fcr: 0x07);
        var sent = new List<byte>();
        uart.Transmitted += sent.Add;
        for (int i = 0; i < 17; i++) uart.Write(Uart16C550.RegData, (byte)i);
        Assert.Equal(16, uart.TransmitLevel);
        Run(uart, 17 * 1215);
        Assert.Equal(Enumerable.Range(0, 16).Select(i => (byte)i), sent);
    }

    [Fact]
    public void FinishTransmitSendsWhatIsWaiting()
    {
        var uart = Configured(fcr: 0x07);
        var sent = new List<byte>();
        uart.Transmitted += sent.Add;
        for (int i = 0; i < 10; i++) uart.Write(Uart16C550.RegData, (byte)i);
        Run(uart, 100);                                         // the first byte is shifting
        uart.FinishTransmit();                                  // a debugger stops the CPU
        Assert.Equal(Enumerable.Range(0, 10).Select(i => (byte)i), sent);
        Assert.Equal(0, uart.TransmitLevel);
        Assert.NotEqual(0, uart.Read(Uart16C550.RegLsr) & 0x20);  // THRE: room for 16 again
    }

    [Fact]
    public void DivisorZeroStopsTheLine()
    {
        var uart = new Uart16C550();
        var sent = new List<byte>();
        uart.Transmitted += sent.Add;
        uart.Write(Uart16C550.RegData, 1);
        uart.Receive(2);
        Run(uart, 100_000);
        Assert.Empty(sent);
        Assert.Equal(0, uart.ReceiveLevel);
    }

    [Fact]
    public void ReceivesAtTheLineRate()
    {
        var uart = Configured(fcr: 0x01);
        uart.Receive(new byte[] { 10, 20, 30 });
        Run(uart, 1214);
        Assert.Equal(0, uart.ReceiveLevel);
        Run(uart, 2 * 1215 + 8);
        Assert.Equal(3, uart.ReceiveLevel);
        Assert.Equal(1, uart.Read(Uart16C550.RegLsr) & Uart16C550.LsrDataReady);
        Assert.Equal(10, uart.Read(Uart16C550.RegData));
        Assert.Equal(20, uart.Read(Uart16C550.RegData));
        Assert.Equal(30, uart.Read(Uart16C550.RegData));
        Assert.Equal(0, uart.Read(Uart16C550.RegLsr) & Uart16C550.LsrDataReady);
        Assert.Equal(0, uart.PendingCount);
    }

    [Fact]
    public void ReceivedDataInterruptAtTheTriggerLevel()
    {
        var uart = Configured(fcr: 0x81);                            // FIFOs, trigger 8
        uart.Write(Uart16C550.RegIer, Uart16C550.IerReceivedData);
        uart.Receive(Enumerable.Range(0, 10).Select(i => (byte)i));
        Run(uart, 7 * 1215 + 100);
        Assert.Equal(7, uart.ReceiveLevel);
        Assert.False(uart.Irq);
        Run(uart, 1215);
        Assert.True(uart.Irq);
        Assert.Equal(0xC4, uart.Read(Uart16C550.RegIir));            // FIFOs on, received data
        uart.Read(Uart16C550.RegData);
        Assert.False(uart.Irq);                                      // below the trigger level again
    }

    [Fact]
    public void CharacterTimeoutBelowTheTriggerLevel()
    {
        var uart = Configured(fcr: 0xC1);                            // trigger 14
        uart.Write(Uart16C550.RegIer, Uart16C550.IerReceivedData);
        uart.Receive(new byte[] { 1, 2, 3 });
        Run(uart, 3 * 1215 + 3 * 1215);
        Assert.False(uart.Irq);
        Run(uart, 1300);                                             // four character times after the last one
        Assert.Equal(0xCC, uart.Read(Uart16C550.RegIir));
        Assert.Equal(1, uart.Read(Uart16C550.RegData));
        Assert.False(uart.Irq);                                      // reading restarts the timer
        Run(uart, 5 * 1215);
        Assert.True(uart.Irq);
    }

    [Fact]
    public void TransmitterEmptyInterrupt()
    {
        var uart = Configured(fcr: 0x01);
        uart.Write(Uart16C550.RegIer, Uart16C550.IerThrEmpty);       // empty already: raised at once
        Assert.True(uart.Irq);
        Assert.Equal(0xC2, uart.Read(Uart16C550.RegIir));
        Assert.False(uart.Irq);                                      // reading IIR cleared it
        uart.Write(Uart16C550.RegData, 0x41);
        uart.Write(Uart16C550.RegData, 0x42);
        uart.Tick(1);
        Assert.False(uart.Irq);                                      // one byte still waits
        Run(uart, 1220);
        Assert.True(uart.Irq);                                       // the FIFO has emptied into the shift register
        uart.Write(Uart16C550.RegData, 0x43);
        Assert.False(uart.Irq);                                      // writing THR clears it
    }

    [Fact]
    public void LineStatusOutranksReceivedData()
    {
        var uart = Configured(fcr: 0x01, mcr: 0x00);
        uart.HardwareFlowControl = false;
        uart.Write(Uart16C550.RegIer, Uart16C550.IerReceivedData | Uart16C550.IerLineStatus);
        uart.Receive(Enumerable.Range(0, 20).Select(i => (byte)i));
        Run(uart, 20 * 1215 + 100);
        Assert.Equal(16, uart.ReceiveLevel);
        Assert.Equal(4, uart.OverrunCount);
        Assert.Equal(0xC6, uart.Read(Uart16C550.RegIir));
        Assert.Equal(Uart16C550.LsrOverrun, uart.Read(Uart16C550.RegLsr) & Uart16C550.LsrOverrun);
        Assert.Equal(0xC4, uart.Read(Uart16C550.RegIir));            // reading LSR cleared the overrun
        Assert.Equal(0, uart.Read(Uart16C550.RegData));              // the first 16 bytes are kept
    }

    [Fact]
    public void AutoRtsStopsTheHostAtTheTriggerLevel()
    {
        var uart = Configured(fcr: 0xC1, mcr: 0x22);                 // trigger 14, RTS + automatic flow control
        uart.Receive(Enumerable.Range(0, 40).Select(i => (byte)i));
        Run(uart, 40 * 1215);
        Assert.Equal(15, uart.ReceiveLevel);
        Assert.Equal(0, uart.OverrunCount);
        Assert.False(uart.Rts);
        Assert.True(uart.InputPaused);
        var received = new List<byte>();
        for (int round = 0; round < 10 && received.Count < 40; round++)
        {
            while ((uart.Read(Uart16C550.RegLsr) & 1) != 0) received.Add(uart.Read(Uart16C550.RegData));
            Run(uart, 20 * 1215);
        }
        Assert.Equal(Enumerable.Range(0, 40).Select(i => (byte)i), received);
        Assert.Equal(0, uart.OverrunCount);
        Assert.True(uart.Rts);
    }

    [Fact]
    public void RtsOffStopsTheHostWithoutAutoFlow()
    {
        var uart = Configured(fcr: 0x01, mcr: 0x00);
        uart.Receive(1);
        Run(uart, 5000);
        Assert.Equal(0, uart.ReceiveLevel);
        uart.Write(Uart16C550.RegMcr, Uart16C550.McrRts);
        Run(uart, 1300);
        Assert.Equal(1, uart.ReceiveLevel);
    }

    [Fact]
    public void AutoCtsHoldsTheTransmitter()
    {
        var uart = Configured(fcr: 0x01, mcr: 0x22);
        var sent = new List<byte>();
        uart.Transmitted += sent.Add;
        uart.HostClearToSend = false;
        Assert.Equal(Uart16C550.MsrDeltaCts, uart.Read(Uart16C550.RegMsr) & 0x11);   // CTS off, changed
        uart.Write(Uart16C550.RegData, 7);
        Run(uart, 5000);
        Assert.Empty(sent);
        uart.HostClearToSend = true;
        Run(uart, 1300);
        Assert.Equal(new byte[] { 7 }, sent);
    }

    [Fact]
    public void ModemStatusInterrupt()
    {
        var uart = Configured();
        uart.Write(Uart16C550.RegIer, Uart16C550.IerModemStatus);
        Assert.False(uart.Irq);
        uart.HostClearToSend = false;
        Assert.Equal(Uart16C550.IirModemStatus, uart.Read(Uart16C550.RegIir));
        uart.Read(Uart16C550.RegMsr);
        Assert.False(uart.Irq);
    }

    [Fact]
    public void LoopbackFeedsTheReceiver()
    {
        var uart = Configured(fcr: 0x01);
        var sent = new List<byte>();
        uart.Transmitted += sent.Add;
        uart.Write(Uart16C550.RegMcr, Uart16C550.McrLoop | Uart16C550.McrRts | Uart16C550.McrOut2);
        Assert.Equal(Uart16C550.MsrCts | Uart16C550.MsrDcd, uart.Read(Uart16C550.RegMsr) & 0xF0);
        uart.Receive(0x99);                                          // the host is cut off in loopback
        uart.Write(Uart16C550.RegData, 0x5A);
        Run(uart, 2600);
        Assert.Empty(sent);
        Assert.Equal(1, uart.ReceiveLevel);
        Assert.Equal(0x5A, uart.Read(Uart16C550.RegData));
    }

    [Fact]
    public void XoffPausesTheHost()
    {
        var uart = Configured(fcr: 0x01);
        uart.Write(Uart16C550.RegData, Uart16C550.Xoff);
        Run(uart, 1300);
        Assert.True(uart.StoppedByXoff);
        uart.Receive(1);
        Run(uart, 5000);
        Assert.Equal(0, uart.ReceiveLevel);
        uart.Write(Uart16C550.RegData, Uart16C550.Xon);
        Run(uart, 1300 + 1300);
        Assert.Equal(1, uart.ReceiveLevel);
    }

    [Fact]
    public void FifoControlClearsTheFifos()
    {
        var uart = Configured(fcr: 0x01);
        uart.Receive(new byte[] { 1, 2 });
        Run(uart, 3000);
        Assert.Equal(2, uart.ReceiveLevel);
        uart.Write(Uart16C550.RegFcr, 0x03);
        Assert.Equal(0, uart.ReceiveLevel);
        Assert.Equal(0xC1, uart.Read(Uart16C550.RegIir));
        uart.Write(Uart16C550.RegFcr, 0x00);
        Assert.False(uart.FifosEnabled);
        Assert.Equal(0x01, uart.Read(Uart16C550.RegIir));
    }

    [Fact]
    public void ABreakIsAZeroByteWithBiSetAheadOfTheQueueAndFlowControl()
    {
        var uart = Configured(fcr: 0x01, mcr: 0x00);          // FIFOs on, RTS off: the host may not send
        uart.Receive((byte)'a');
        uart.Write(Uart16C550.RegIer, Uart16C550.IerLineStatus);
        Assert.True(uart.SendBreak());
        Assert.True(uart.Irq);                                 // a receiver line status interrupt
        byte lsr = uart.Read(Uart16C550.RegLsr);
        Assert.Equal(Uart16C550.LsrBreak | Uart16C550.LsrDataReady, lsr & (Uart16C550.LsrBreak | Uart16C550.LsrDataReady));
        Assert.Equal(0, uart.Read(Uart16C550.RegLsr) & Uart16C550.LsrBreak);   // reading LSR clears BI
        Assert.False(uart.Irq);
        Assert.Equal(0, uart.Read(Uart16C550.RegData));
        Assert.Equal(1, uart.PendingCount);                    // the queued 'a' still waits for RTS
    }
}
