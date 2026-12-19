using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>The Hopper 6502 SBC v2 running the new BIOS (CompactFlash file system, 16550 UART).</summary>
public sealed class BiosMachine : BoardConsole
{
    /// <summary>Boots a v2 board at a clock with a card of a number of sectors (default 32 MB).</summary>
    /// <param name="format">Writes an empty file system to the card before reset.</param>
    public BiosMachine(bool format = true, long clockHz = HopperSbcV2.FastClockHz, int cardSectors = 65536, bool boot = true)
        : base(new HopperSbcV2(clockHz, cardSectors))
    {
        var bios = Builds.Bios(clockHz);
        Sbc.LoadRom(bios.Image, (ushort)bios.Origin);
        if (format) Disk.Format();
        if (boot) Boot();
    }

    /// <summary>The emulated board.</summary>
    public HopperSbcV2 Sbc => (HopperSbcV2)Board;

    /// <inheritdoc/>
    public override string Prompt => "$ ";

    /// <inheritdoc/>
    protected override string HexCommand(string name) => $"hex {name}";

    /// <inheritdoc/>
    protected override string SendHex => "send hex:\n";

    /// <summary>The commands for /bin (Applets/Commands): ls, pwd, mkdir, rmdir, rm, mv, cp, cat, df.</summary>
    public static readonly string[] CommandNames = { "ls", "pwd", "mkdir", "rmdir", "rm", "mv", "cp", "cat", "df", "time", "more", "head", "tail", "wc", "grep", "cmp", "echo", "touch", "du", "join" };

    /// <summary>Writes the commands into /bin on the card (before boot), as "Install /bin" would.</summary>
    public BiosMachine WithCommands()
    {
        var disk = Disk;
        foreach (string name in CommandNames) disk.Write("bin/" + name, Builds.Applet($"Commands/{name}.asm").Image, true);
        return this;
    }

    /// <summary>The card's file system, read and written directly.</summary>
    public CfDisk Disk => new(Sbc.Card.Image);
}
