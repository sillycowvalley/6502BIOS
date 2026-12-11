namespace Hopper6502.Emu;

/// <summary>
/// One 8-bit VIA port as seen from the pins. Every pin has a pull-up: a pin is low when the VIA
/// drives it low (DDR bit 1, OR bit 0) or when something outside pulls it low (<see cref="ExternalLow"/>).
/// A pin the VIA drives high can still be pulled low from outside (wired-AND), which suits I2C.
/// </summary>
public sealed class ViaPort
{
    /// <summary>The output register (ORA / ORB).</summary>
    public byte Output { get; private set; }

    /// <summary>The data direction register: 1 = output.</summary>
    public byte Direction { get; private set; }

    /// <summary>Pins the VIA itself drives low.</summary>
    public byte DrivenLow => (byte)(Direction & ~Output);

    /// <summary>Pins pulled low by external devices. Setting it does not raise <see cref="Changed"/>.</summary>
    public byte ExternalLow { get; set; }

    /// <summary>The level on each pin: 1 = high.</summary>
    public byte Pins => (byte)~(DrivenLow | ExternalLow);

    /// <summary>Raised after the VIA changes <see cref="Output"/> or <see cref="Direction"/>.</summary>
    public event Action? Changed;

    /// <summary>
    /// What the CPU reads from the port register: OR for output pins, the pin level for inputs.
    /// (Port A on a real 6522 always reads the pins; with pull-ups the difference only shows
    /// when an output driven high is pulled low.)
    /// </summary>
    public byte ReadRegister() => (byte)((Output & Direction) | (Pins & ~Direction));

    internal void SetOutput(byte value)
    {
        Output = value;
        Changed?.Invoke();
    }

    internal void SetDirection(byte value)
    {
        Direction = value;
        Changed?.Invoke();
    }

    internal void Reset()
    {
        Output = 0;
        Direction = 0;
        Changed?.Invoke();
    }
}

/// <summary>
/// A W65C22 VIA. Modelled: ports A and B with data direction, timer 1 (one-shot and free-run,
/// no PB7 output), timer 2 one-shot (not pulse counting), the interrupt flag and enable registers.
/// The shift register, PCR and the CA/CB handshake lines only hold their values.
/// </summary>
public sealed class Via65C22
{
    /// <summary>Register offsets, in the order they appear from the VIA's base address.</summary>
    public const int PortB = 0, PortA = 1, DdrB = 2, DdrA = 3, T1CL = 4, T1CH = 5, T1LL = 6, T1LH = 7,
        T2CL = 8, T2CH = 9, Sr = 10, Acr = 11, Pcr = 12, Ifr = 13, Ier = 14, PortANoHandshake = 15;

    /// <summary>IFR / IER bit for timer 1.</summary>
    public const byte Timer1Flag = 0x40;

    /// <summary>IFR / IER bit for timer 2.</summary>
    public const byte Timer2Flag = 0x20;

    private ushort timer1Counter;
    private ushort timer1Latch;
    private bool timer1Armed;
    private bool timer1Reload;
    private ushort timer2Counter;
    private byte timer2LatchLow;
    private bool timer2Armed;
    private byte interruptFlags;
    private byte interruptEnable;
    private byte shiftRegister;
    private byte auxiliaryControl;
    private byte peripheralControl;

    /// <summary>Port A pins (GPIO 0-7; PA0 is the user LED).</summary>
    public ViaPort A { get; } = new();

    /// <summary>Port B pins (GPIO 8-15; PB0 = SCL, PB1 = SDA).</summary>
    public ViaPort B { get; } = new();

    /// <summary>True while the VIA pulls its IRQ output low: some enabled flag is set.</summary>
    public bool Irq => (interruptFlags & interruptEnable & 0x7F) != 0;

    /// <summary>Timer 1's counter.</summary>
    public ushort Timer1Counter => timer1Counter;

    /// <summary>Timer 1's latch.</summary>
    public ushort Timer1Latch => timer1Latch;

    /// <summary>Timer 2's counter.</summary>
    public ushort Timer2Counter => timer2Counter;

    /// <summary>Clears the registers a hardware reset clears (not the timers, latches or SR).</summary>
    public void Reset()
    {
        interruptFlags = 0;
        interruptEnable = 0;
        auxiliaryControl = 0;
        peripheralControl = 0;
        timer1Armed = false;
        timer2Armed = false;
        A.Reset();
        B.Reset();
    }

    /// <summary>Reads a register; reading T1CL or T2CL clears that timer's flag.</summary>
    public byte Read(int register)
    {
        switch (register & 15)
        {
            case T1CL:
                interruptFlags &= unchecked((byte)~Timer1Flag);
                return (byte)timer1Counter;
            case T2CL:
                interruptFlags &= unchecked((byte)~Timer2Flag);
                return (byte)timer2Counter;
            default:
                return Peek(register);
        }
    }

    /// <summary>Reads a register without side effects.</summary>
    public byte Peek(int register) => (register & 15) switch
    {
        PortB => B.ReadRegister(),
        PortA or PortANoHandshake => A.ReadRegister(),
        DdrB => B.Direction,
        DdrA => A.Direction,
        T1CL => (byte)timer1Counter,
        T1CH => (byte)(timer1Counter >> 8),
        T1LL => (byte)timer1Latch,
        T1LH => (byte)(timer1Latch >> 8),
        T2CL => (byte)timer2Counter,
        T2CH => (byte)(timer2Counter >> 8),
        Sr => shiftRegister,
        Acr => auxiliaryControl,
        Pcr => peripheralControl,
        Ifr => (byte)(interruptFlags | (Irq ? 0x80 : 0)),
        _ => (byte)(interruptEnable | 0x80), // IER
    };

    /// <summary>Writes a register.</summary>
    public void Write(int register, byte value)
    {
        switch (register & 15)
        {
            case PortB: B.SetOutput(value); break;
            case PortA:
            case PortANoHandshake: A.SetOutput(value); break;
            case DdrB: B.SetDirection(value); break;
            case DdrA: A.SetDirection(value); break;
            case T1CL:
            case T1LL:
                timer1Latch = (ushort)((timer1Latch & 0xFF00) | value);
                break;
            case T1CH:
                timer1Latch = (ushort)((timer1Latch & 0x00FF) | (value << 8));
                timer1Counter = timer1Latch;
                timer1Reload = false;
                timer1Armed = true;
                interruptFlags &= unchecked((byte)~Timer1Flag);
                break;
            case T1LH:
                timer1Latch = (ushort)((timer1Latch & 0x00FF) | (value << 8));
                interruptFlags &= unchecked((byte)~Timer1Flag);
                break;
            case T2CL:
                timer2LatchLow = value;
                break;
            case T2CH:
                timer2Counter = (ushort)(timer2LatchLow | (value << 8));
                timer2Armed = true;
                interruptFlags &= unchecked((byte)~Timer2Flag);
                break;
            case Sr: shiftRegister = value; break;
            case Acr: auxiliaryControl = value; break;
            case Pcr: peripheralControl = value; break;
            case Ifr:
                interruptFlags &= (byte)~(value & 0x7F);
                break;
            default: // IER: bit 7 set = enable the bits given, clear = disable them
                if ((value & 0x80) != 0) interruptEnable |= (byte)(value & 0x7F);
                else interruptEnable &= (byte)~(value & 0x7F);
                break;
        }
    }

    /// <summary>
    /// Cycles until a timer does more than count down: timer 1 reloads, or a timer that can still
    /// set its flag reaches zero. A <see cref="Tick"/> of fewer cycles only moves the counters.
    /// </summary>
    public long CyclesToNextEvent
    {
        get
        {
            long next = long.MaxValue;
            if (timer1Reload) next = 1;
            else if (timer1Armed || (auxiliaryControl & 0x40) != 0) next = timer1Counter + 1L;
            if ((auxiliaryControl & 0x20) == 0 && timer2Armed) next = Math.Min(next, timer2Counter + 1L);
            return next;
        }
    }

    /// <summary>
    /// Advances the timers by some clock cycles (the VIA's phase 2 is the CPU clock).
    /// Timer 1 counts N, N-1 .. 0, 0xFFFF: the flag is set as it passes zero, and in free-run
    /// mode (ACR bit 6) the counter then reloads from the latch, so the period is N + 2 cycles.
    /// </summary>
    public void Tick(int cycles)
    {
        bool freeRun = (auxiliaryControl & 0x40) != 0;
        bool timer2Counting = (auxiliaryControl & 0x20) == 0;
        if (cycles < CyclesToNextEvent)
        {
            // nothing but counting before the next event: both counters just move down (and wrap)
            timer1Counter = (ushort)(timer1Counter - cycles);
            if (timer2Counting) timer2Counter = (ushort)(timer2Counter - cycles);
            return;
        }
        for (int i = 0; i < cycles; i++)
        {
            if (timer1Reload)
            {
                timer1Counter = timer1Latch;
                timer1Reload = false;
            }
            else
            {
                if (timer1Counter == 0)
                {
                    if (timer1Armed)
                    {
                        interruptFlags |= Timer1Flag;
                        timer1Armed = freeRun;
                    }
                    timer1Reload = freeRun;
                }
                timer1Counter--;
            }

            if (timer2Counting)
            {
                if (timer2Counter == 0 && timer2Armed)
                {
                    interruptFlags |= Timer2Flag;
                    timer2Armed = false;
                }
                timer2Counter--;
            }
        }
    }
}
