namespace Hopper6502.Emu;

/// <summary>Memory as the CPU sees it: 16-bit addresses, one byte at a time.</summary>
public interface IBus
{
    /// <summary>Reads a byte. Reading an I/O register may have side effects (clearing a flag).</summary>
    byte Read(ushort address);

    /// <summary>Writes a byte.</summary>
    void Write(ushort address, byte value);

    /// <summary>Reads a byte without side effects, for debuggers. Defaults to <see cref="Read"/>.</summary>
    byte Peek(ushort address) => Read(address);

    /// <summary>
    /// A dummy bus cycle: the CPU puts an address on the bus and reads, but uses nothing
    /// (an index cycle, the second read of a read-modify-write, an implied instruction's second
    /// cycle). It has no side effects here; a board that counts wait states per bus cycle
    /// (<see cref="HopperSbcV2"/>) uses it. Does nothing by default.
    /// </summary>
    void Idle(ushort address) { }
}
