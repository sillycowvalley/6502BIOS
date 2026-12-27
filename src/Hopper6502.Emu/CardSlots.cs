namespace Hopper6502.Emu;

/// <summary>
/// A Reggie-16 expansion card in one of the v3 board's slots. Cards answer at 16-bit word
/// addresses from 0x3FC0 to 0x3FFF.
/// </summary>
public interface ISlotCard
{
    /// <summary>True when the card answers at a word address.</summary>
    bool Answers(ushort address);

    /// <summary>Reads a word: a read may have side effects.</summary>
    ushort Read(ushort address);

    /// <summary>Writes a word.</summary>
    void Write(ushort address, ushort value);

    /// <summary>The slots' RST: power-on and the reset button.</summary>
    void Reset();

    /// <summary>True while the card pulls the slots' /IRQ low.</summary>
    bool Irq => false;

    /// <summary>Advances the card by CPU cycles.</summary>
    void Tick(int cycles) { }

    /// <summary>CPU cycles until <see cref="Tick"/> does more than count.</summary>
    long CyclesToNextEvent => long.MaxValue;
}

/// <summary>
/// The v3 board's card window (Boards/HopperSBCv3/HopperSBCv3.md, The cards' addresses): 32 bytes at
/// 0xE000 through which the 8-bit CPU reaches the cards' 16-bit words. One byte, 0xE008, is the high
/// byte every card shares: a write stores the high byte there first, then the low byte at the word's
/// address, which makes the access; a read loads the low byte first, which makes the access and
/// holds the word's high byte for a read of 0xE008.
/// </summary>
public sealed class CardSlots
{
    /// <summary>The window's address.</summary>
    public const ushort WindowBase = 0xE000;

    /// <summary>The window's size.</summary>
    public const int WindowSize = 0x20;

    /// <summary>The high byte's place in the window (0xE008).</summary>
    public const int HighByte = 0x08;

    /// <summary>The PHI2 rises U11 counts for an access to a card.</summary>
    public const int CardCount = 4;

    /// <summary>The PHI2 rises U11 counts for the high byte.</summary>
    public const int HighByteCount = 2;

    private byte highOut;
    private byte highIn;

    /// <summary>The cards in the slots, in any order: no two may answer at one address.</summary>
    public List<ISlotCard> Cards { get; } = new();

    /// <summary>True for an address in the window.</summary>
    public static bool Contains(ushort address) => address >= WindowBase && address < WindowBase + WindowSize;

    /// <summary>
    /// The word address a byte of the window (0 to 0x1F) reaches: A0-A2 are the CPU's, and U12 makes
    /// A5 = not A3, A4 = A3 and A4, A3 = A3 or not A4; A6-A13 are tied high, A14 and A15 low.
    /// </summary>
    public static ushort WordAddress(int offset)
    {
        bool a3 = (offset & 0x08) != 0, a4 = (offset & 0x10) != 0;
        return (ushort)(0x3FC0 | (offset & 7) | (a3 || !a4 ? 0x08 : 0) | (a3 && a4 ? 0x10 : 0) | (a3 ? 0 : 0x20));
    }

    /// <summary>The PHI2 rises an access at a byte of the window is held for.</summary>
    internal static int Count(int offset) => offset == HighByte ? HighByteCount : CardCount;

    /// <summary>Reads a byte of the window. With no card at the word it reads 0: the slots' data lines are pulled down.</summary>
    internal byte Read(int offset)
    {
        if (offset == HighByte) return highIn;
        ushort address = WordAddress(offset);
        ushort word = Cards.Find(c => c.Answers(address))?.Read(address) ?? 0;
        highIn = (byte)(word >> 8);
        return (byte)word;
    }

    /// <summary>Writes a byte of the window.</summary>
    internal void Write(int offset, byte value)
    {
        if (offset == HighByte)
        {
            highOut = value;
            return;
        }
        ushort address = WordAddress(offset);
        Cards.Find(c => c.Answers(address))?.Write(address, (ushort)(highOut << 8 | value));
    }

    /// <summary>What a debugger sees: the held high byte, and 0xFF for a card, which a look must not disturb.</summary>
    internal byte Peek(int offset) => offset == HighByte ? highIn : (byte)0xFF;

    /// <summary>True while a card pulls /IRQ low.</summary>
    internal bool Irq
    {
        get
        {
            foreach (ISlotCard card in Cards)
                if (card.Irq) return true;
            return false;
        }
    }

    internal void Tick(int cycles)
    {
        foreach (ISlotCard card in Cards) card.Tick(cycles);
    }

    internal long CyclesToNextEvent
    {
        get
        {
            long next = long.MaxValue;
            foreach (ISlotCard card in Cards) next = Math.Min(next, card.CyclesToNextEvent);
            return next;
        }
    }

    internal void Reset()
    {
        foreach (ISlotCard card in Cards) card.Reset();
    }
}
