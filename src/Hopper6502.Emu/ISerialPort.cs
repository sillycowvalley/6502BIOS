namespace Hopper6502.Emu;

/// <summary>
/// A board's serial port as the board and the host terminal see it: the CPU's registers on one
/// side, the host's bytes on the other. <see cref="Uart16C550"/> (v2) and <see cref="Ft245Fifo"/> (v3).
/// </summary>
public interface ISerialPort
{
    /// <summary>Raised (on the emulation thread) for each byte the firmware sends to the host.</summary>
    event Action<byte>? Transmitted;

    /// <summary>True while the chip requests an interrupt.</summary>
    bool Irq { get; }

    /// <summary>Host bytes not yet read by the firmware.</summary>
    int PendingCount { get; }

    /// <summary>True while the firmware has asked the host to stop sending (XOFF, or RTS off).</summary>
    bool InputPaused { get; }

    /// <summary>Queues a byte from the host. Thread-safe.</summary>
    void Receive(byte value);

    /// <summary>Queues bytes from the host. Thread-safe.</summary>
    void Receive(IEnumerable<byte> values);

    /// <summary>Drops host bytes not yet received. Thread-safe.</summary>
    void ClearReceiveQueue();

    /// <summary>A hardware reset.</summary>
    void Reset();

    /// <summary>
    /// Cycles until the port does more than count: a byte moves, or a timeout passes. A
    /// <see cref="Tick"/> of fewer cycles changes nothing else (the board's idle fast-forward relies on it).
    /// </summary>
    long CyclesToNextEvent { get; }

    /// <summary>Advances time by CPU cycles.</summary>
    void Tick(int cycles);

    /// <summary>Reads a register (with side effects).</summary>
    byte Read(int register);

    /// <summary>Reads a register without side effects.</summary>
    byte Peek(int register);

    /// <summary>Writes a register.</summary>
    void Write(int register, byte value);

    /// <summary>
    /// A serial BREAK from the host (the Reggie terminal's Ctrl+C under `CSI ? 83 h`): the line held at
    /// space, at once, ahead of anything queued and whatever flow control says. False for a port that
    /// has no line to break (the v3 board's USB FIFO), whose host sends 0x03 instead.
    /// </summary>
    bool SendBreak() => false;
}
