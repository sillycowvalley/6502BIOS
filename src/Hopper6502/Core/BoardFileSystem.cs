using System.Text;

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
}

/// <summary>A file on the board's EEPROM.</summary>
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
/// </list>
/// Read only: files are written through the BIOS (RECEIVE). UI-free.
/// </summary>
public sealed class BoardFileSystem
{
    private const int SectorSize = 256;
    private readonly byte[] eeprom;

    public BoardFileSystem(byte[] eeprom)
    {
        if (eeprom.Length != 0x10000) throw new ArgumentException("An EEPROM image is 64 KB.", nameof(eeprom));
        this.eeprom = eeprom;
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

    /// <summary>False for a blank or unrecognised EEPROM (FORMAT it at the BIOS prompt).</summary>
    public bool IsFormatted => Layout != FileSystemLayout.None;

    /// <summary>The first sector that can hold file data.</summary>
    private int FirstDataSector => Layout == FileSystemLayout.HF1 ? 3 : 2;

    /// <summary>The files, in directory order.</summary>
    public IReadOnlyList<BoardFile> Files { get; }

    /// <summary>Bytes in free sectors.</summary>
    public int FreeBytes => IsFormatted
        ? Enumerable.Range(FirstDataSector, 256 - FirstDataSector).Count(s => eeprom[s] == 0) * SectorSize : 0;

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
