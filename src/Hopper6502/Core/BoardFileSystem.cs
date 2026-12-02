using System.Text;

namespace Hopper6502;

/// <summary>A file on the board's EEPROM.</summary>
public sealed record BoardFile(string Name, int Length, bool IsExecutable, int StartSector);

/// <summary>
/// Reads the BIOS's EEPROM file system from a 64 KB image (the layout in the original BIOS's
/// Files/File.asm): sector 0 is the FAT (one byte per 256-byte sector: 0 free, 1 end of chain,
/// else the next sector), the directory starts at sector 1 and chains through the FAT, and each
/// 16-byte entry holds the length (bit 15: executable), the start sector and the name (the last
/// character has bit 7 set). Read only: files are written through the BIOS (RECEIVE). UI-free.
/// </summary>
public sealed class BoardFileSystem
{
    private const int SectorSize = 256;
    private readonly byte[] eeprom;

    public BoardFileSystem(byte[] eeprom)
    {
        if (eeprom.Length != 0x10000) throw new ArgumentException("An EEPROM image is 64 KB.", nameof(eeprom));
        this.eeprom = eeprom;
        IsFormatted = eeprom[0] == 0x01 && eeprom[1] is 0x01 or >= 2;
        if (IsFormatted) Files = ReadDirectory();
    }

    /// <summary>False for a blank or unrecognised EEPROM (FORMAT it at the BIOS prompt).</summary>
    public bool IsFormatted { get; }

    /// <summary>The files, in directory order.</summary>
    public IReadOnlyList<BoardFile> Files { get; } = Array.Empty<BoardFile>();

    /// <summary>Bytes in free sectors.</summary>
    public int FreeBytes => IsFormatted ? Enumerable.Range(2, 254).Count(s => eeprom[s] == 0) * SectorSize : 0;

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
        while (bytes.Count < file.Length && sector >= 2 && sector <= 255 && seen.Add(sector))
        {
            int take = Math.Min(SectorSize, file.Length - bytes.Count);
            bytes.AddRange(eeprom.AsSpan(sector * SectorSize, take).ToArray());
            sector = eeprom[sector];
        }
        return bytes.ToArray();
    }
}
