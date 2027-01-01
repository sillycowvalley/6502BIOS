using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// The board page's release (src/Hopper6502.Board.Browser, Docs/BoardPage.md): the v2 BIOS ROM and
/// a 32 MB card with /bin and /usr filled, the same files the IDE's Install /bin and Install /usr
/// put there (<see cref="BinPrograms"/>, <see cref="UsrFiles"/>), written straight into the image
/// with <see cref="CardWriter"/>. Built when the page is published (src/Hopper6502.BoardImage).
/// The page's board runs at <see cref="ClockHz"/>, and the ROM is built for it.
/// <see cref="Refresh"/> brings a visitor's card up to the release, keeping their own files. UI-free.
/// </summary>
public static class BoardRelease
{
    /// <summary>The card's size: 65536 sectors of 512 bytes (32 MB), as the IDE's card.</summary>
    public const int CardSectors = 65536;

    /// <summary>The clock the page's board runs at, and its BIOS is built for: 16 MHz, the web emulator's speed of record.</summary>
    public const long ClockHz = HopperSbcV2.OverclockHz;

    /// <summary>
    /// The BIOS and the release card, built from the repository above a folder. Errors name what
    /// did not build (the release is not made then).
    /// </summary>
    public static (AssemblyResult? Bios, byte[]? Card, List<string> Errors) Build(string repositoryRoot)
    {
        var errors = new List<string>();
        var store = HostFiles.Current;
        string? Text(string path) => store.FileExists(path) ? store.ReadText(path) : null;

        string? biosPath = RomImage.FindDefaultBios(repositoryRoot);
        AssemblyResult? bios = null;
        if (biosPath == null) errors.Add("BIOS/BIOS.asm is not there.");
        else
        {
            bios = BuiltPrograms.Build(biosPath, Text, AssemblerOptions.HopperSbcV2DefinesFor(ClockHz));
            if (!bios.Success) errors.Add($"BIOS.asm: {bios.Messages.FirstOrDefault(m => !m.IsWarning)}");
        }

        var (programs, binErrors) = BinPrograms.Build(Text, repositoryRoot);
        errors.AddRange(binErrors);
        if (programs.Count == 0) errors.Add("No programs for /bin were found.");
        var leftOut = new List<string>();
        var usr = UsrFiles.Find(repositoryRoot, leftOut);
        if (usr.Count == 0) errors.Add("No files for /usr were found.");
        if (UsrFiles.LeftOutMessage(leftOut) is { } message) errors.Add(message);
        if (errors.Count > 0) return (bios, null, errors);
        return (bios, Card(programs, usr), errors);
    }

    /// <summary>A fresh card: the file system, /bin with the programs, /usr with its folders and files.</summary>
    public static byte[] Card(IEnumerable<BinProgram> programs, IEnumerable<UsrFile> usr)
    {
        var card = new byte[CardSectors * CardWriter.SectorSize];
        var writer = new CardWriter(card);
        writer.Format();
        foreach (var file in programs.SelectMany(p => p.Files())) writer.Write(file.Path, file.Data, file.Flags);
        foreach (string folder in UsrFiles.Folders) writer.MakeFolder(folder);
        foreach (var file in usr) writer.Write(file.Path, file.Data, 0);
        return card;
    }

    /// <summary>
    /// The visitor's card brought up to the release: a copy of the release card with every folder
    /// and file of theirs whose path the release does not have. What the release has (all of /bin
    /// and /usr's release files) is the release's; a file of theirs that does not fit is left out
    /// and named. A card with no file system gives the release card.
    /// </summary>
    public static (byte[] Card, List<string> LeftOut) Refresh(byte[] userCard, byte[] releaseCard)
    {
        var card = (byte[])releaseCard.Clone();
        var writer = new CardWriter(card);
        var leftOut = new List<string>();
        foreach (var item in new CardWriter(userCard).Items())
        {
            if (writer.Exists(item.Path)) continue;
            try
            {
                if (item.IsFolder) writer.MakeFolder(item.Path);
                else writer.Write(item.Path, item.Data!, item.Flags);
            }
            catch (Exception ex) when (ex is InvalidOperationException or ArgumentException)
            {
                leftOut.Add(item.Path);
            }
        }
        return (card, leftOut);
    }

    /// <summary>The ROM as the page keeps it: its origin (2 bytes, low first), then its bytes to 0xFFFF.</summary>
    public static byte[] RomFile(AssemblyResult bios) =>
        new[] { (byte)bios.Origin, (byte)(bios.Origin >> 8) }.Concat(bios.Image).ToArray();

    /// <summary>The ROM's bytes and origin back from <see cref="RomFile"/>.</summary>
    public static (byte[] Image, int Origin) ReadRomFile(byte[] file) => (file[2..], file[0] | file[1] << 8);
}
