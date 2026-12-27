namespace Hopper6502.Emu;

/// <summary>
/// The Reggie-16 keyboard and mouse card (TTLSim, <c>Input_Module.md</c>) in one of the v3 board's slots: a
/// 16550 whose eight registers are the low bytes of eight words, receiving at 115,200 baud what a CH9350
/// module sends for the USB keyboard and mouse plugged into it. Its interrupt is the slots' /IRQ.
///
/// The module sends a frame a report: 0x57 0xAB, then 0x01 and the keyboard's eight bytes (the modifiers, a 0,
/// the keys down, up to six) or 0x02 and the mouse's four (the buttons, dx, dy, the wheel, each a signed
/// byte), and 8 ms at least between them. While a key is held it also sends 0x57 0xAB 0x80 0xFF now and
/// then, which the model leaves out (<see cref="Send"/> can send it). There is no flow control: a full FIFO
/// loses bytes. Keys and the mouse may be moved from any thread.
/// </summary>
public sealed class InputCard : ISlotCard
{
    /// <summary>The word of the 16550's first register.</summary>
    public const ushort BaseWord = 0x3FE8;

    /// <summary>The least time from one report to the next: a 125 Hz mouse's.</summary>
    public const int ReportsPerSecond = 125;

    /// <summary>HID usages of the modifiers.</summary>
    public const int LeftControl = 0xE0, LeftShift = 0xE1, LeftAlt = 0xE2;

    private readonly HopperBoard board;
    private readonly object gate = new();
    private readonly Queue<(byte[] Bytes, long Hold)> reports = new();
    private readonly List<byte> keys = new();
    private byte modifiers;
    private byte buttons;
    private long nextAt;
    private volatile int pending;

    /// <summary>A card with a keyboard and a mouse in it, nothing pressed.</summary>
    public InputCard(HopperBoard board)
    {
        this.board = board;
        Uart = new Uart16C550(board.ClockHz) { HardwareFlowControl = false, SoftwareFlowControl = false };
    }

    /// <summary>The card's 16550.</summary>
    public Uart16C550 Uart { get; }

    /// <summary>Reports the module has not sent yet.</summary>
    public int Pending => pending;

    /// <inheritdoc/>
    public bool Irq => Uart.Irq;

    /// <inheritdoc/>
    public bool Answers(ushort word) => (word & 0xFFF8) == BaseWord;

    /// <inheritdoc/>
    public ushort Read(ushort word) => Uart.Read(word & 7);

    /// <inheritdoc/>
    public void Write(ushort word, ushort value) => Uart.Write(word & 7, (byte)value);

    /// <summary>RST resets the 16550; the module, which has its own reset, goes on.</summary>
    public void Reset() => Uart.Reset();

    /// <inheritdoc/>
    public void Tick(int cycles)
    {
        if (pending > 0 && board.Cycles >= nextAt)
        {
            lock (gate)
            {
                var (bytes, hold) = reports.Dequeue();
                pending = reports.Count;
                Uart.Receive(bytes);
                nextAt = board.Cycles + bytes.Length * board.ClockHz / 11_520 + hold;
            }
        }
        Uart.Tick(cycles);
    }

    /// <inheritdoc/>
    public long CyclesToNextEvent => pending > 0 ? Math.Min(Uart.CyclesToNextEvent, Math.Max(1, nextAt - board.Cycles)) : Uart.CyclesToNextEvent;

    /// <summary>A key down, by its HID usage: 0x04 to 0x67, or a modifier, 0xE0 to 0xE7. More than six at once are not reported.</summary>
    public void KeyDown(int usage)
    {
        lock (gate)
        {
            if (usage is >= 0xE0 and <= 0xE7) modifiers |= (byte)(1 << usage - 0xE0);
            else if (keys.Contains((byte)usage) || keys.Count == 6) return;
            else keys.Add((byte)usage);
            Keyboard();
        }
    }

    /// <summary>A key up.</summary>
    public void KeyUp(int usage)
    {
        lock (gate)
        {
            if (usage is >= 0xE0 and <= 0xE7) modifiers &= (byte)~(1 << usage - 0xE0);
            else if (!keys.Remove((byte)usage)) return;
            Keyboard();
        }
    }

    /// <summary>Every key up, as when the window that types on it loses the focus.</summary>
    public void AllKeysUp()
    {
        lock (gate)
        {
            if (modifiers == 0 && keys.Count == 0) return;
            modifiers = 0;
            keys.Clear();
            Keyboard();
        }
    }

    /// <summary>The keys as they are stay so for this long before the next report.</summary>
    public void Hold(int milliseconds)
    {
        lock (gate) Queue(Array.Empty<byte>(), milliseconds * board.ClockHz / 1000);
    }

    /// <summary>The mouse moved, in dots right and down, and its wheel turned, in notches away from the user.</summary>
    public void MouseMove(int dx, int dy, int wheel = 0)
    {
        lock (gate)
        {
            do
            {
                int x = Math.Clamp(dx, -127, 127), y = Math.Clamp(dy, -127, 127);
                Queue(new byte[] { 0x57, 0xAB, 0x02, buttons, (byte)x, (byte)y, (byte)wheel });
                dx -= x;
                dy -= y;
                wheel = 0;
            }
            while (dx != 0 || dy != 0);
        }
    }

    /// <summary>A mouse button down or up: 0 the left, 1 the right, 2 the middle.</summary>
    public void MouseButton(int button, bool down)
    {
        lock (gate) buttons = (byte)(down ? buttons | 1 << button : buttons & ~(1 << button));
        MouseMove(0, 0);
    }

    /// <summary>Bytes as they are, sent together as a report is: a broken frame, say.</summary>
    public void Send(params byte[] bytes)
    {
        lock (gate) Queue(bytes);
    }

    /// <summary>Types text on a US keyboard, a key down and up a character ("\r" is Enter).</summary>
    public void Type(string text)
    {
        foreach (char c in text)
        {
            var (usage, shift) = KeyOf(c);
            if (usage == 0) throw new ArgumentException($"no key types '{c}'", nameof(text));
            Press(usage, shift ? LeftShift : 0);
        }
    }

    /// <summary>A key pressed and let go, with a modifier (0 for none) held around it.</summary>
    public void Press(int usage, int modifier = 0, int holdMilliseconds = 0)
    {
        if (modifier != 0) KeyDown(modifier);
        KeyDown(usage);
        if (holdMilliseconds > 0) Hold(holdMilliseconds);
        KeyUp(usage);
        if (modifier != 0) KeyUp(modifier);
    }

    private const string Plain = "1234567890\r\x1B\b\t -=[]\\\0;'`,./";
    private const string Shifted = "!@#$%^&*()\0\0\0\0\0_+{}|\0:\"~<>?";

    /// <summary>The key that types a character on a US keyboard, by its usage, and whether with Shift; 0 for none.</summary>
    public static (int Usage, bool Shift) KeyOf(char c)
    {
        if (c is >= 'a' and <= 'z') return (c - 'a' + 4, false);
        if (c is >= 'A' and <= 'Z') return (c - 'A' + 4, true);
        if (c == 0) return (0, false);
        int at = Plain.IndexOf(c);
        if (at >= 0) return (0x1E + at, false);
        at = Shifted.IndexOf(c);
        return at >= 0 ? (0x1E + at, true) : (0, false);
    }

    private void Keyboard()
    {
        var frame = new byte[11];
        frame[0] = 0x57;
        frame[1] = 0xAB;
        frame[2] = 0x01;
        frame[3] = modifiers;
        keys.CopyTo(frame, 5);
        Queue(frame);
    }

    private void Queue(byte[] bytes, long? hold = null)
    {
        reports.Enqueue((bytes, hold ?? board.ClockHz / ReportsPerSecond));
        pending = reports.Count;
    }
}
