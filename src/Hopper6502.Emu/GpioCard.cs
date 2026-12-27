namespace Hopper6502.Emu;

/// <summary>
/// The Reggie-16 GPIO card (TTLSim, <c>GPIO_Module.md</c>) in one of the v3 board's slots: sixteen lines,
/// each an input or an output as its bit of the direction word says. A write to the data word goes to the
/// output latch, whatever the directions; a read of it gives the lines as they stand, outputs too. An input
/// with nothing on it reads 0: the card pulls every line down.
/// </summary>
public sealed class GpioCard : ISlotCard
{
    /// <summary>The word that writes the latch and reads the lines.</summary>
    public const ushort DataWord = 0x3FCD;

    /// <summary>The word that holds the directions: a 1 makes its line an output.</summary>
    public const ushort DirectionWord = 0x3FC9;

    /// <summary>The output latch: noise until it is written, and kept through a reset, as the card's '574s keep it.</summary>
    public ushort Latch { get; private set; } = (ushort)new Random(HopperBoard.DefaultRamSeed).Next(0x10000);

    /// <summary>The direction word: 0 (every line an input) after a reset.</summary>
    public ushort Direction { get; private set; }

    /// <summary>The levels outside, which the lines that are inputs read.</summary>
    public ushort Inputs { get; set; }

    /// <summary>The sixteen lines as they stand.</summary>
    public ushort Lines => (ushort)(Latch & Direction | Inputs & ~Direction);

    /// <inheritdoc/>
    public bool Answers(ushort address) => address is DataWord or DirectionWord;

    /// <inheritdoc/>
    public ushort Read(ushort address) => address == DataWord ? Lines : Direction;

    /// <inheritdoc/>
    public void Write(ushort address, ushort value)
    {
        if (address == DataWord) Latch = value;
        else Direction = value;
    }

    /// <inheritdoc/>
    public void Reset() => Direction = 0;
}
