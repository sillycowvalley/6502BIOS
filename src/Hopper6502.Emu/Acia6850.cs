namespace Hopper6502.Emu;

/// <summary>
/// An MC6850 ACIA. Register 0 is control (write) / status (read), register 1 is data.
/// Transmission is immediate: a byte written to the data register is passed to
/// <see cref="Transmitted"/> at once and TDRE stays set. Bytes from the host wait in a queue:
/// the next one reaches the receive data register only after the CPU has read the previous one
/// and at least <see cref="CyclesPerByte"/> cycles have passed since it arrived.
/// </summary>
public sealed class Acia6850 : ISerialPort
{
    /// <summary>Status bit: receive data register full.</summary>
    public const byte StatusRdrf = 0x01;
    /// <summary>Status bit: transmit data register empty.</summary>
    public const byte StatusTdre = 0x02;
    /// <summary>Status bit: the ACIA is requesting an interrupt.</summary>
    public const byte StatusIrq = 0x80;

    /// <summary>XON: the firmware is ready for more input.</summary>
    public const byte Xon = 0x11;
    /// <summary>XOFF: the firmware's input buffer is nearly full.</summary>
    public const byte Xoff = 0x13;

    private readonly object queueLock = new();
    private readonly Queue<byte> hostQueue = new();
    private byte control = 0x03;
    private byte receiveData;
    private bool receiveFull;
    private bool stoppedByXoff;
    private long cyclesSinceDelivery = long.MaxValue / 2;

    /// <summary>Raised (on the emulation thread) for each byte the CPU transmits.</summary>
    public event Action<byte>? Transmitted;

    /// <summary>Minimum cycles between received bytes (0 = as fast as the CPU reads them).</summary>
    public int CyclesPerByte { get; set; }

    /// <summary>When true (the default) a transmitted XOFF pauses input from the host until XON.</summary>
    public bool FlowControl { get; set; } = true;

    /// <summary>True while the control register's master reset (bits 1:0 = 11) is selected.</summary>
    public bool InMasterReset => (control & 0x03) == 0x03;

    /// <summary>True while the firmware has sent XOFF (and not yet XON).</summary>
    public bool StoppedByXoff => stoppedByXoff;

    /// <inheritdoc/>
    public bool InputPaused => stoppedByXoff;

    /// <summary>The number of host bytes still waiting to be received.</summary>
    public int PendingCount
    {
        get
        {
            lock (queueLock) return hostQueue.Count + (receiveFull ? 1 : 0);
        }
    }

    /// <summary>True while the ACIA pulls its IRQ output low.</summary>
    public bool Irq
    {
        get
        {
            if (InMasterReset) return false;
            bool receiveInterrupt = (control & 0x80) != 0 && receiveFull;
            bool transmitInterrupt = (control & 0x60) == 0x20; // TDRE is always set
            return receiveInterrupt || transmitInterrupt;
        }
    }

    /// <summary>The status register: RDRF, TDRE and IRQ.</summary>
    public byte Status
    {
        get
        {
            if (InMasterReset) return 0;
            int value = StatusTdre;
            if (receiveFull) value |= StatusRdrf;
            if (Irq) value |= StatusIrq;
            return (byte)value;
        }
    }

    /// <summary>Queues bytes from the host (a terminal or a paste). Thread-safe.</summary>
    public void Receive(byte value)
    {
        lock (queueLock) hostQueue.Enqueue(value);
    }

    /// <summary>Queues several bytes from the host. Thread-safe.</summary>
    public void Receive(IEnumerable<byte> values)
    {
        lock (queueLock)
        {
            foreach (byte value in values) hostQueue.Enqueue(value);
        }
    }

    /// <summary>Drops any host bytes not yet received. Thread-safe.</summary>
    public void ClearReceiveQueue()
    {
        lock (queueLock) hostQueue.Clear();
    }

    /// <summary>A hardware reset: the chip powers up in master reset until the firmware writes control.</summary>
    public void Reset()
    {
        control = 0x03;
        receiveFull = false;
        stoppedByXoff = false;
    }

    /// <summary>Reads a register: reading data clears RDRF.</summary>
    public byte Read(int register)
    {
        if ((register & 1) == 0) return Status;
        receiveFull = false;
        return receiveData;
    }

    /// <summary>Reads a register without side effects.</summary>
    public byte Peek(int register) => (register & 1) == 0 ? Status : receiveData;

    /// <summary>Writes control (register 0) or transmit data (register 1).</summary>
    public void Write(int register, byte value)
    {
        if ((register & 1) == 0)
        {
            control = value;
            if (InMasterReset)
            {
                receiveFull = false;
                stoppedByXoff = false;
            }
            return;
        }
        if (FlowControl)
        {
            if (value == Xoff) stoppedByXoff = true;
            else if (value == Xon) stoppedByXoff = false;
        }
        Transmitted?.Invoke(value);
    }

    /// <summary>
    /// Cycles until a waiting byte is delivered. A <see cref="Tick"/> of fewer cycles only counts.
    /// </summary>
    public long CyclesToNextEvent
    {
        get
        {
            if (receiveFull || InMasterReset || stoppedByXoff) return long.MaxValue;
            lock (queueLock)
            {
                if (hostQueue.Count == 0) return long.MaxValue;
            }
            return Math.Max(1, CyclesPerByte - cyclesSinceDelivery);
        }
    }

    /// <summary>Advances time: moves the next host byte into the receive register when it is due.</summary>
    public void Tick(int cycles)
    {
        cyclesSinceDelivery += cycles;
        if (receiveFull || InMasterReset || stoppedByXoff || cyclesSinceDelivery < CyclesPerByte) return;
        lock (queueLock)
        {
            if (hostQueue.Count == 0) return;
            receiveData = hostQueue.Dequeue();
        }
        receiveFull = true;
        cyclesSinceDelivery = 0;
    }
}
