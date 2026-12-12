using System.Text;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>Which BIOS's file system an EEPROM holds.</summary>
public enum FileSystemLayout
{
    /// <summary>Blank, or not recognised: FORMAT it at the BIOS prompt.</summary>
    None,

    /// <summary>The original Hopper BIOS's (tests/TestData/Kernel/Files/File.asm).</summary>
    Hopper,

    /// <summary>The new BIOS's (Docs/FileSystem.md), with the 'HF1' signature.</summary>
    HF1,

    /// <summary>The new BIOS's on the v2 board's CompactFlash card (Docs/FileSystem.md), with the 'HF4' signature.</summary>
    HF4,

    /// <summary>The new BIOS's in the v3 board's flash (Docs/FileSystem.md), with the 'HF3' signature.</summary>
    HF3,
}

/// <summary>A file on the board's EEPROM or card.</summary>
public sealed record BoardFile(string Name, int Length, bool IsExecutable, int StartSector);

/// <summary>
/// Reads the EEPROM file system from a 64 KB image, in either BIOS's layout. Both use 256-byte
/// sectors with a FAT in sector 0 (one byte per sector: 0 free, 1 last sector of a chain, else
/// the next sector) and 16-byte directory entries whose length has bit 15 set for executables.
/// <list type="bullet">
/// <item><b>HF1</b> (the new BIOS, Docs/FileSystem.md): FAT bytes 0-2 are 'H' 'F' '1'; the
/// directory is sectors 1 and 2; an entry is the name (13 bytes, zero padded), the first
/// sector, then the length.</item>
/// <item><b>Hopper</b> (the original BIOS, Files/File.asm): FAT[0] = 1; the directory starts at
/// sector 1 and chains through the FAT; an entry is the length, the start sector, then the name
/// (its last character has bit 7 set).</item>
/// <item><b>HF4</b> (the new BIOS on the v2 board's CompactFlash card, Docs/FileSystem.md):
/// 512-byte sectors; sector 0 is the header ('H' 'F' '4', the volume's sectors, the free count);
/// sectors 1-256 the table (a 16-bit word per sector: 0 free, 0xFFFF the end of a chain, else the
/// next sector); sectors 257-320 the directory of 1024 32-byte entries (the name, 16 bytes zero
/// padded; flags, bit 7 executable, bit 6 folder; the folder it is in, its entry + 1 or 0 for the
/// root; the first sector; a 24-bit length). Files in folders are listed by their path
/// ("BIN/LS.COM"); folders themselves are not listed.</item>
/// <item><b>HF3</b> (the new BIOS in the v3 board's 512K flash, Docs/FileSystem.md): 4K clusters and
/// metadata slots, read with <see cref="Hf3Volume"/>.</item>
/// </list>
/// Read only: files are written through the BIOS (RECEIVE). UI-free.
/// </summary>
public sealed class BoardFileSystem
{
    private const int SectorSize = 256;

    /// <summary>The card's sector size (HF4).</summary>
    private const int CardSectorSize = 512;

    /// <summary>
    /// The sectors at the start of a card that hold its header, table and directory: enough to
    /// list the files (HF4).
    /// </summary>
    public const int CardMetadataSectors = 321;

    private const int CardEntries = 1024;

    private const int CardDirectorySector = 257;
    private readonly byte[] eeprom;
    private readonly Hf3Volume? flash;

    /// <param name="eeprom">
    /// A v1 EEPROM's 64 KB, a v3 flash's 512K, or a v2 card image (all of it, or its first
    /// <see cref="CardMetadataSectors"/> sectors to list the files; a file read past the end of
    /// the bytes given comes back short).
    /// </param>
    public BoardFileSystem(byte[] eeprom)
    {
        this.eeprom = eeprom;
        if (eeprom.Length == Sst39Flash.Size)
        {
            flash = new Hf3Volume(eeprom);
            Layout = flash.IsFormatted ? FileSystemLayout.HF3 : FileSystemLayout.None;
            Files = flash.Files.Select(f => new BoardFile(f.Name, f.Length, f.IsExecutable, f.FirstCluster)).ToList();
            return;
        }
        if (eeprom.Length != 0x10000)
        {
            if (eeprom.Length < CardMetadataSectors * CardSectorSize || eeprom.Length % CardSectorSize != 0)
                throw new ArgumentException("An EEPROM image is 64 KB; a card image is whole 512-byte sectors, at least the header, table and directory.", nameof(eeprom));
            Layout = eeprom[0] == 'H' && eeprom[1] == 'F' && eeprom[2] == '4' ? FileSystemLayout.HF4 : FileSystemLayout.None;
            IsCard = true;
            Files = Layout == FileSystemLayout.HF4 ? ReadHf4Directory() : Array.Empty<BoardFile>();
            return;
        }
        Layout = eeprom[0] == 'H' && eeprom[1] == 'F' && eeprom[2] == '1' ? FileSystemLayout.HF1
            : eeprom[0] == 0x01 && eeprom[1] >= 1 ? FileSystemLayout.Hopper
            : FileSystemLayout.None;
        Files = Layout switch
        {
            FileSystemLayout.HF1 => ReadHf1Directory(),
            FileSystemLayout.Hopper => ReadDirectory(),
            _ => Array.Empty<BoardFile>(),
        };
    }

    /// <summary>Which layout the image holds.</summary>
    public FileSystemLayout Layout { get; }

    /// <summary>True for a v2 card image (formatted or not), false for a v1 EEPROM.</summary>
    public bool IsCard { get; }

    /// <summary>False for a blank or unrecognised EEPROM (FORMAT it at the BIOS prompt).</summary>
    public bool IsFormatted => Layout != FileSystemLayout.None;

    /// <summary>The first sector that can hold file data.</summary>
    private int FirstDataSector => Layout == FileSystemLayout.HF1 ? 3 : 2;

    /// <summary>The files, in directory order.</summary>
    public IReadOnlyList<BoardFile> Files { get; }

    /// <summary>Bytes in free sectors (on a card, the header's free count).</summary>
    public long FreeBytes => flash != null ? (flash.IsFormatted ? flash.FreeBytes : 0)
        : Layout == FileSystemLayout.HF4 ? (long)Word(5) * CardSectorSize
        : IsFormatted ? Enumerable.Range(FirstDataSector, 256 - FirstDataSector).Count(s => eeprom[s] == 0) * SectorSize : 0;

    private int Word(int at) => eeprom[at] | (eeprom[at + 1] << 8);

    private int CardEntryAt(int entry) => CardDirectorySector * CardSectorSize + entry * 32;

    private string CardName(int at)
    {
        var name = new StringBuilder();
        for (int i = 0; i < 16 && eeprom[at + i] != 0; i++) name.Append((char)eeprom[at + i]);
        return name.ToString();
    }

    private List<BoardFile> ReadHf4Directory()
    {
        var files = new List<BoardFile>();
        for (int entry = 0; entry < CardEntries; entry++)
        {
            int at = CardEntryAt(entry);
            if (eeprom[at] == 0 || (eeprom[at + 16] & 0x40) != 0) continue;     // unused, or a folder
            string name = CardName(at);
            for (int parent = Word(at + 17), guard = 0; parent != 0 && parent <= CardEntries && guard < 64; guard++)
            {
                int folder = CardEntryAt(parent - 1);
                name = CardName(folder) + "/" + name;
                parent = Word(folder + 17);
            }
            int length = eeprom[at + 21] | (eeprom[at + 22] << 8) | (eeprom[at + 23] << 16);
            files.Add(new BoardFile(name, length, (eeprom[at + 16] & 0x80) != 0, Word(at + 19)));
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
            if (start + take > eeprom.Length) break;                     // only the metadata was given
            bytes.AddRange(eeprom.AsSpan(start, take).ToArray());
            sector = Word(CardSectorSize + sector * 2);
        }
        return bytes.ToArray();
    }

    private List<BoardFile> ReadHf1Directory()
    {
        var files = new List<BoardFile>();
        for (int sector = 1; sector <= 2; sector++)
        {
            for (int entry = 0; entry < 16; entry++)
            {
                int at = sector * SectorSize + entry * 16;
                if (eeprom[at] == 0) continue;
                var name = new StringBuilder();
                for (int i = 0; i < 13 && eeprom[at + i] != 0; i++) name.Append((char)eeprom[at + i]);
                int raw = eeprom[at + 14] | (eeprom[at + 15] << 8);
                files.Add(new BoardFile(name.ToString(), raw & 0x7FFF, (raw & 0x8000) != 0, eeprom[at + 13]));
            }
        }
        return files;
    }

    private List<BoardFile> ReadDirectory()
    {
        var files = new List<BoardFile>();
        var seen = new HashSet<int>();
        int sector = 1;
        while (sector >= 1 && sector <= 255 && seen.Add(sector))
        {
            for (int entry = 0; entry < 16; entry++)
            {
                int at = sector * SectorSize + entry * 16;
                int raw = eeprom[at] | (eeprom[at + 1] << 8);
                if (raw == 0) continue;
                var name = new StringBuilder();
                for (int i = 0; i < 13; i++)
                {
                    byte b = eeprom[at + 3 + i];
                    name.Append((char)(b & 0x7F));
                    if ((b & 0x80) != 0) break;
                }
                files.Add(new BoardFile(name.ToString(), raw & 0x7FFF, (raw & 0x8000) != 0, eeprom[at + 2]));
            }
            int next = eeprom[sector];
            if (next < 2) break;
            sector = next;
        }
        return files;
    }

    /// <summary>A file's bytes, following its sector chain, or null if there is no such file.</summary>
    public byte[]? Read(string name)
    {
        var file = Files.FirstOrDefault(f => string.Equals(f.Name, name, StringComparison.OrdinalIgnoreCase));
        if (file == null) return null;
        if (flash != null) return flash.Read(name);
        if (Layout == FileSystemLayout.HF4) return ReadHf4(file);
        var bytes = new List<byte>(file.Length);
        var seen = new HashSet<int>();
        int sector = file.StartSector;
        while (bytes.Count < file.Length && sector >= FirstDataSector && sector <= 255 && seen.Add(sector))
        {
            int take = Math.Min(SectorSize, file.Length - bytes.Count);
            bytes.AddRange(eeprom.AsSpan(sector * SectorSize, take).ToArray());
            sector = eeprom[sector];
        }
        return bytes.ToArray();
    }
}
