namespace Hopper6502.Emu;

/// <summary>
/// The v3 board's USB serial: an FTDI FT245R (FT240X the alternate) parallel FIFO, with the
/// status / control register the glue adds. Register 0 (0xE8) is the FIFO: a read takes the next
/// received byte (RD#), a write queues a byte to send (WR). Register 1 (0xE9) is status on a read:
/// bit 7 a byte is waiting (RXF# low), bit 6 there is room to send (TXE# low), bit 0 the receive
/// interrupt is enabled; on a write bit 0 enables the interrupt. The interrupt is RXF# low AND the
/// enable. Reset clears the enable; the FIFOs are the chip's and keep their bytes.
/// <para>The host side: bytes from the PC enter the 128-byte receive buffer one every
/// <see cref="CyclesPerByte"/> while there is room (a full buffer holds the PC off: USB flow
/// control, nothing is lost). A byte written reaches the PC (<see cref="Transmitted"/>) at once, as
/// with the ACIA, but takes room in the 256-byte transmit buffer until USB would have taken it, at
/// the same rate: so TXE# (status bit 6) behaves as on the chip.</para>
/// </summary>
public sealed class Ft245Fifo : ISerialPort
{
    /// <summary>The FT245R's receive buffer (FT240X: 512).</summary>
    public const int ReceiveBufferSize = 128;

    /// <summary>The FT245R's transmit buffer (FT240X: 512).</summary>
    public const int TransmitBufferSize = 256;

    /// <summary>Status bits.</summary>
    public const byte StatusReceived = 0x80, StatusRoom = 0x40, StatusEnable = 0x01;

    private readonly object queueLock = new();
    private readonly Queue<byte> hostQueue = new();      // the PC's bytes not yet in the chip
    private readonly Queue<byte> receive = new();        // in the chip, for the CPU
    private int transmit;                                // bytes in the chip, for the PC
    private bool enable;
    private long rxCycles, txCycles;

    /// <param name="cyclesPerByte">CPU cycles per byte each way (80 at 8 MHz: 100 KB/s, a fair USB full-speed rate).</param>
    public Ft245Fifo(int cyclesPerByte = 80) { CyclesPerByte = cyclesPerByte; }

    /// <inheritdoc/>
    public event Action<byte>? Transmitted;

    /// <summary>CPU cycles per byte each way between the chip and the PC.</summary>
    public int CyclesPerByte { get; set; }

    /// <summary>True while the receive interrupt is enabled.</summary>
    public bool InterruptEnabled => enable;

    /// <summary>Bytes in the chip waiting for the CPU.</summary>
    public int ReceiveLevel => receive.Count;

    /// <summary>Bytes in the chip waiting to go to the PC.</summary>
    public int TransmitLevel => transmit;

    /// <inheritdoc/>
    public bool Irq => enable && receive.Count > 0;

    /// <inheritdoc/>
    public int PendingCount
    {
        get
        {
            lock (queueLock) return hostQueue.Count + receive.Count;
        }
    }

    /// <inheritdoc/>
    public bool InputPaused => receive.Count >= ReceiveBufferSize;

    /// <summary>The status register.</summary>
    public byte Status => (byte)((receive.Count > 0 ? StatusReceived : 0)
        | (transmit < TransmitBufferSize ? StatusRoom : 0)
        | (enable ? StatusEnable : 0));

    /// <inheritdoc/>
    public void Receive(byte value)
    {
        lock (queueLock) hostQueue.Enqueue(value);
    }

    /// <inheritdoc/>
    public void Receive(IEnumerable<byte> values)
    {
        lock (queueLock)
        {
            foreach (byte value in values) hostQueue.Enqueue(value);
        }
    }

    /// <inheritdoc/>
    public void ClearReceiveQueue()
    {
        lock (queueLock) hostQueue.Clear();
    }

    /// <summary>The board's reset: the interrupt enable clears (the chip itself is not reset).</summary>
    public void Reset() => enable = false;

    /// <summary>Power off and on: the buffers empty too.</summary>
    public void PowerOn()
    {
        enable = false;
        receive.Clear();
        transmit = 0;
    }

    /// <inheritdoc/>
    public byte Read(int register)
    {
        if ((register & 1) != 0) return Status;
        return receive.Count > 0 ? receive.Dequeue() : (byte)0xFF;   // RD# with RXF# high: not allowed; the bus floats
    }

    /// <inheritdoc/>
    public byte Peek(int register) =>
        (register & 1) != 0 ? Status : receive.Count > 0 ? receive.Peek() : (byte)0xFF;

    /// <inheritdoc/>
    public void Write(int register, byte value)
    {
        if ((register & 1) != 0)
        {
            enable = (value & StatusEnable) != 0;
            return;
        }
        if (transmit >= TransmitBufferSize) return;                         // WR with TXE# high is lost
        transmit++;
        Transmitted?.Invoke(value);
    }

    /// <summary>
    /// Cycles until a byte time ends with a byte to move (in from the PC, or out of the transmit
    /// buffer). A <see cref="Tick"/> of fewer cycles only counts.
    /// </summary>
    public long CyclesToNextEvent
    {
        get
        {
            int per = Math.Max(1, CyclesPerByte);
            long next = transmit > 0 ? per - txCycles : long.MaxValue;
            if (receive.Count < ReceiveBufferSize && HostWaiting) next = Math.Min(next, per - rxCycles);
            return Math.Max(1, next);
        }
    }

    private bool HostWaiting
    {
        get { lock (queueLock) return hostQueue.Count > 0; }
    }

    /// <inheritdoc/>
    /// <remarks>A byte time starts when there is a byte to move: with none, the count stays at 0.</remarks>
    public void Tick(int cycles)
    {
        int per = Math.Max(1, CyclesPerByte);
        if (receive.Count < ReceiveBufferSize && HostWaiting)
        {
            rxCycles += cycles;
            while (rxCycles >= per)
            {
                rxCycles -= per;
                if (receive.Count >= ReceiveBufferSize) { rxCycles = 0; break; }
                lock (queueLock)
                {
                    if (hostQueue.Count == 0) { rxCycles = 0; break; }
                    receive.Enqueue(hostQueue.Dequeue());
                }
            }
        }
        else rxCycles = 0;
        if (transmit > 0)
        {
            txCycles += cycles;
            while (txCycles >= per)
            {
                txCycles -= per;
                if (transmit == 0) { txCycles = 0; break; }
                transmit--;
            }
        }
        else txCycles = 0;
    }
}
