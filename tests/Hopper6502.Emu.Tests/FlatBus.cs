using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>64 KB of plain RAM for CPU tests.</summary>
internal sealed class FlatBus : IBus
{
    public byte[] Memory { get; } = new byte[0x10000];

    public byte Read(ushort address) => Memory[address];

    public void Write(ushort address, byte value) => Memory[address] = value;

    /// <summary>Copies bytes into memory at an address.</summary>
    public void Load(ushort origin, params byte[] bytes) => bytes.CopyTo(Memory, origin);

    /// <summary>Points a vector (0xFFFA, 0xFFFC or 0xFFFE) at an address.</summary>
    public void SetVector(ushort vector, ushort target)
    {
        Memory[vector] = (byte)target;
        Memory[vector + 1] = (byte)(target >> 8);
    }
}
