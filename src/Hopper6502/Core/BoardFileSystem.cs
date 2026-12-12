using System.Text;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>Which file system a disk image holds.</summary>
public enum FileSystemLayout
{
    /// <summary>Blank, or not recognised: FORMAT it at the BIOS prompt.</summary>
    None,

    /// <summary>The new BIOS's on the v2 board's CompactFlash card (Docs/FileSystem.md), with the 'HF4' signature.</summary>
    HF4,

    /// <summary>The new BIOS's in the v3 board's flash (Docs/FileSystem.md), with the 'HF3' signature.</summary>
    HF3,
}

/// <summary>A file on the board's card or flash.</summary>
public sealed record BoardFile(string Name, int Length, bool IsExecutable, int StartSector);

/// <summary>
/// Reads the BIOS file system from a disk image.
/// <list type="bullet">
/// <item><b>HF4</b> (the v2 board's CompactFlash card, Docs/FileSystem.md):
/// 512-byte sectors; sector 0 is the header ('H' 'F' '4', the volume's sectors, the free count);
/// sectors 1-256 the table (a 16-bit word per sector: 0 free, 0xFFFF the end of a chain, else the
/// next sector); sectors 257-320 the directory of 1024 32-byte entries (the name, 16 bytes zero
/// padded; flags, bit 7 executable, bit 6 folder; the folder it is in, its entry + 1 or 0 for the
/// root; the first sector; a 24-bit length). Files in folders are listed by their path
/// ("bin/ls"); folders themselves are not listed.</item>
/// <item><b>HF3</b> (the v3 board's 512K flash, Docs/FileSystem.md): 4K clusters and
/// metadata slots, read with <see cref="Hf3Volume"/>.</item>
/// </list>
/// Read only: files are written through the BIOS (RECEIVE). UI-free.
/// </summary>
public sealed class BoardFileSystem
{
    /// <summary>The card's sector size (HF4).</summary>
    private const int CardSectorSize = 512;

    /// <summary>
    /// The sectors at the start of a card that hold its header, table and directory: enough to
    /// list the files (HF4).
    /// </summary>
    public const int CardMetadataSectors = 321;

    private const int CardEntries = 1024;

    private const int CardDirectorySector = 257;
    private readonly byte[] disk;
    private readonly Hf3Volume? flash;

    /// <param name="disk">
    /// A v3 flash's 512K, or a v2 card image (all of it, or its first
    /// <see cref="CardMetadataSectors"/> sectors to list the files; a file read past the end of
    /// the bytes given comes back short).
    /// </param>
    public BoardFileSystem(byte[] disk)
    {
        this.disk = disk;
        if (disk.Length == Sst39Flash.Size)
        {
            flash = new Hf3Volume(disk);
            Layout = flash.IsFormatted ? FileSystemLayout.HF3 : FileSystemLayout.None;
            Files = flash.Files.Select(f => new BoardFile(f.Name, f.Length, f.IsExecutable, f.FirstCluster)).ToList();
            return;
        }
        if (disk.Length < CardMetadataSectors * CardSectorSize || disk.Length % CardSectorSize != 0)
            throw new ArgumentException("A card image is whole 512-byte sectors, at least the header, table and directory.", nameof(disk));
        Layout = disk[0] == 'H' && disk[1] == 'F' && disk[2] == '4' ? FileSystemLayout.HF4 : FileSystemLayout.None;
        IsCard = true;
        Files = Layout == FileSystemLayout.HF4 ? ReadHf4Directory() : Array.Empty<BoardFile>();
    }

    /// <summary>Which layout the image holds.</summary>
    public FileSystemLayout Layout { get; }

    /// <summary>True for a v2 card image (formatted or not), false for a v3 flash.</summary>
    public bool IsCard { get; }

    /// <summary>False for a blank or unrecognised disk (FORMAT it at the BIOS prompt).</summary>
    public bool IsFormatted => Layout != FileSystemLayout.None;

    /// <summary>The files, in directory order.</summary>
    public IReadOnlyList<BoardFile> Files { get; }

    /// <summary>Free bytes (on a card, the header's free count).</summary>
    public long FreeBytes => flash != null ? (flash.IsFormatted ? flash.FreeBytes : 0)
        : Layout == FileSystemLayout.HF4 ? (long)Word(5) * CardSectorSize : 0;

    private int Word(int at) => disk[at] | (disk[at + 1] << 8);

    private int CardEntryAt(int entry) => CardDirectorySector * CardSectorSize + entry * 32;

    private string CardName(int at)
    {
        var name = new StringBuilder();
        for (int i = 0; i < 16 && disk[at + i] != 0; i++) name.Append((char)disk[at + i]);
        return name.ToString();
    }

    private List<BoardFile> ReadHf4Directory()
    {
        var files = new List<BoardFile>();
        for (int entry = 0; entry < CardEntries; entry++)
        {
            int at = CardEntryAt(entry);
            if (disk[at] == 0 || (disk[at + 16] & 0x40) != 0) continue;     // unused, or a folder
            string name = CardName(at);
            for (int parent = Word(at + 17), guard = 0; parent != 0 && parent <= CardEntries && guard < 64; guard++)
            {
                int folder = CardEntryAt(parent - 1);
                name = CardName(folder) + "/" + name;
                parent = Word(folder + 17);
            }
            int length = disk[at + 21] | (disk[at + 22] << 8) | (disk[at + 23] << 16);
            files.Add(new BoardFile(name, length, (disk[at + 16] & 0x80) != 0, Word(at + 19)));
        }
        return files;
    }

    private byte[] ReadHf4(BoardFile file)
    {
        int volume = Word(3);
        var bytes = new List<byte>(file.Length);
        var seen = new HashSet<int>();
        int sector = file.StartSector;
        while (bytes.Count < file.Length && sector >= CardMetadataSectors && sector < volume && seen.Add(sector))
        {
            int start = sector * CardSectorSize;
            int take = Math.Min(CardSectorSize, file.Length - bytes.Count);
            if (start + take > disk.Length) break;                     // only the metadata was given
            bytes.AddRange(disk.AsSpan(start, take).ToArray());
            sector = Word(CardSectorSize + sector * 2);
        }
        return bytes.ToArray();
    }

    /// <summary>
    /// A file's bytes, following its sector chain, or null if there is no such file. Card names are
    /// case-sensitive (bin/ls); the v3 flash's are not.
    /// </summary>
    public byte[]? Read(string name)
    {
        var compare = flash != null ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;
        var file = Files.FirstOrDefault(f => string.Equals(f.Name, name, compare));
        if (file == null) return null;
        return flash != null ? flash.Read(name) : ReadHf4(file);
    }
}
