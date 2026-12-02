namespace Hopper6502.Emu;

/// <summary>A device on the I2C bus, seen a byte at a time. The bus does the bit-level work.</summary>
public interface II2cDevice
{
    /// <summary>The 7-bit address the device answers to.</summary>
    byte Address { get; }

    /// <summary>The device was addressed after a START or repeated START. Returns true to acknowledge.</summary>
    bool Start(bool read);

    /// <summary>A byte from the master. Returns true to acknowledge.</summary>
    bool Write(byte value);

    /// <summary>The next byte for the master.</summary>
    byte Read();

    /// <summary>A STOP condition ended the transfer.</summary>
    void Stop();
}

/// <summary>
/// An I2C bus with pull-ups on SCL and SDA. Each line is the wired-AND of the master (the
/// firmware bit-banging through the VIA) and the slave side, which this class drives on
/// behalf of whichever device is addressed: it detects START / STOP, shifts bits in on
/// SCL rising edges, and drives ACKs and read data while SCL is low.
/// Devices never stretch the clock.
/// </summary>
public sealed class I2cBus
{
    private enum Phase { Idle, Address, Receive, Transmit }

    private readonly List<II2cDevice> devices = new();
    private II2cDevice? selected;
    private Phase phase = Phase.Idle;
    private bool readTransfer;
    private bool masterScl = true;
    private bool masterSda = true;
    private bool slaveSdaLow;
    private bool lastScl = true;
    private bool lastSda = true;
    private int clocks;
    private byte shift;
    private bool masterAcked;

    /// <summary>The devices on the bus.</summary>
    public IReadOnlyList<II2cDevice> Devices => devices;

    /// <summary>The level on SCL (true = high).</summary>
    public bool Scl => masterScl;

    /// <summary>The level on SDA (true = high).</summary>
    public bool Sda => masterSda && !slaveSdaLow;

    /// <summary>Raised when a START (or repeated START) is seen.</summary>
    public event Action? StartSeen;

    /// <summary>Raised when a STOP is seen.</summary>
    public event Action? StopSeen;

    /// <summary>Adds a device.</summary>
    public void Attach(II2cDevice device) => devices.Add(device);

    /// <summary>Sets what the master drives: true releases the line (the pull-up makes it high).</summary>
    public void SetMaster(bool sclReleased, bool sdaReleased)
    {
        masterScl = sclReleased;
        masterSda = sdaReleased;
        bool scl = Scl;
        bool sda = Sda;

        if (scl && lastScl && sda != lastSda)
        {
            if (sda) OnStop();
            else OnStart();
        }
        else if (scl && !lastScl)
        {
            OnClockRise(sda);
        }
        else if (!scl && lastScl)
        {
            OnClockFall();
        }

        lastScl = Scl;
        lastSda = Sda;
    }

    private void OnStart()
    {
        phase = Phase.Address;
        clocks = 0;
        shift = 0;
        slaveSdaLow = false;
        StartSeen?.Invoke();
    }

    private void OnStop()
    {
        selected?.Stop();
        selected = null;
        phase = Phase.Idle;
        slaveSdaLow = false;
        StopSeen?.Invoke();
    }

    private void OnClockRise(bool sda)
    {
        if (phase == Phase.Idle) return;
        clocks++;
        if (clocks <= 8)
        {
            // Data bit: the slave shifts it in when receiving (the master samples it when transmitting).
            if (phase != Phase.Transmit) shift = (byte)((shift << 1) | (sda ? 1 : 0));
        }
        else if (phase == Phase.Transmit)
        {
            masterAcked = !sda; // ninth clock: the master's ACK or NACK
        }
    }

    private void OnClockFall()
    {
        if (phase == Phase.Idle || clocks == 0) return;
        if (phase == Phase.Transmit)
        {
            if (clocks < 8)
            {
                PresentBit(clocks);
            }
            else if (clocks == 8)
            {
                slaveSdaLow = false; // release SDA for the master's ACK
            }
            else
            {
                clocks = 0;
                if (masterAcked) LoadNextByte();
                else phase = Phase.Idle; // NACK: the master is done reading; wait for STOP
            }
            return;
        }

        // Address or Receive
        if (clocks == 8)
        {
            bool ack;
            if (phase == Phase.Address)
            {
                readTransfer = (shift & 1) != 0;
                selected = devices.FirstOrDefault(d => d.Address == shift >> 1);
                ack = selected != null && selected.Start(readTransfer);
                if (!ack) selected = null;
            }
            else
            {
                ack = selected != null && selected.Write(shift);
            }
            slaveSdaLow = ack;
        }
        else if (clocks == 9)
        {
            slaveSdaLow = false;
            clocks = 0;
            shift = 0;
            if (selected == null) phase = Phase.Idle;
            else if (phase == Phase.Address && readTransfer)
            {
                phase = Phase.Transmit;
                LoadNextByte();
            }
            else
            {
                phase = Phase.Receive;
            }
        }
    }

    private void LoadNextByte()
    {
        shift = selected!.Read();
        PresentBit(0);
    }

    private void PresentBit(int index)
    {
        slaveSdaLow = (shift & (0x80 >> index)) == 0;
    }
}
