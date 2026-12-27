namespace Hopper6502.Emu;

/// <summary>A write that reached the sound card's chip: the register, its value and the board's cycle count.</summary>
public readonly record struct SoundWrite(int Register, byte Value, long Cycles);

/// <summary>
/// The Reggie-16 sound card (TTLSim, <c>Reggie16_Sound_Card.md</c>) in one of the v3 board's slots: a
/// YM2149F at 2 MHz behind two write-only words. A write to the register word selects a register (a
/// number of 16 or more selects none); a write to the value word goes to the register selected. The
/// model keeps the writes, as Ida's does, and gives them to <see cref="Stream"/>, which makes the sound.
/// </summary>
public sealed class SoundCard : ISlotCard
{
    /// <summary>The word that selects a register.</summary>
    public const ushort RegisterWord = 0x3FCE;

    /// <summary>The word that writes the register selected.</summary>
    public const ushort ValueWord = 0x3FCF;

    /// <summary>The card's contract: every write comes at least this long after the last.</summary>
    public const int SpacingNs = 1_250;

    private readonly HopperBoard board;
    private readonly long spacing;
    private readonly byte[] registers = new byte[16];
    private int selected = -1;
    private long lastWrite;
    private bool written;

    /// <summary>A card on a board, its chip silent.</summary>
    public SoundCard(HopperBoard board)
    {
        this.board = board;
        spacing = (SpacingNs * board.ClockHz + 999_999_999) / 1_000_000_000;
    }

    /// <summary>Where the card is heard: each write goes to it with its cycle. Null: nowhere.</summary>
    public SoundStream? Stream { get; set; }

    /// <summary>Every write that reached a register, in order, on a card with no <see cref="Stream"/>. A test may clear it.</summary>
    public List<SoundWrite> Writes { get; } = new();

    /// <summary>The chip's sixteen registers.</summary>
    public IReadOnlyList<byte> Registers => registers;

    /// <summary>Writes made sooner than <see cref="SpacingNs"/> after the last.</summary>
    public int Crowded { get; private set; }

    /// <summary>Values written while no register was selected.</summary>
    public int Strays { get; private set; }

    /// <inheritdoc/>
    public bool Answers(ushort address) => address is RegisterWord or ValueWord;

    /// <summary>0: the card has no read, so the slots' pull-downs answer.</summary>
    public ushort Read(ushort address) => 0;

    /// <inheritdoc/>
    public void Write(ushort address, ushort value)
    {
        if (written && board.Cycles - lastWrite < spacing) Crowded++;
        written = true;
        lastWrite = board.Cycles;
        byte low = (byte)value;
        if (address == RegisterWord) selected = low < 16 ? low : -1;
        else if (selected < 0) Strays++;
        else
        {
            registers[selected] = low;
            if (Stream != null) Stream.Post(board.Cycles, selected, low);
            else Writes.Add(new SoundWrite(selected, low, board.Cycles));
        }
    }

    /// <summary>RST clears the chip: every register 0, silent.</summary>
    public void Reset()
    {
        Array.Clear(registers);
        selected = -1;
        written = false;
        for (int register = 0; register < 16; register++) Stream?.Post(board.Cycles, register, 0);
    }
}
