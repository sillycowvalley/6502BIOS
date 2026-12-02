using System.Text;

namespace Hopper6502.Bios.Tests;

/// <summary>A file on the EEPROM.</summary>
public sealed record DiskFile(string Name, int Length, bool Executable, int FirstSector);

/// <summary>
/// The BIOS file system (Docs/FileSystem.md) read and written directly in the EEPROM's bytes,
/// to set up and check tests without going through the console.
/// </summary>
public sealed class BiosDisk
{
    private const int SectorSize = 256;
    private readonly byte[] data;

    public BiosDisk(byte[] eeprom) { data = eeprom; }

    private int Fat(int sector) => data[sector];

    /// <summary>Writes an empty file system.</summary>
    public void Format()
    {
        Array.Clear(data, 0, 3 * SectorSize);
        data[0] = (byte)'H';
        data[1] = (byte)'F';
        data[2] = (byte)'1';
    }

    /// <summary>The files in directory order.</summary>
    public List<DiskFile> Files()
    {
        var files = new List<DiskFile>();
        for (int dir = 1; dir <= 2; dir++)
        {
            for (int e = 0; e < 16; e++)
            {
                int at = dir * SectorSize + e * 16;
                if (data[at] == 0) continue;
                int nameLength = 0;
                while (nameLength < 13 && data[at + nameLength] != 0) nameLength++;
                string name = Encoding.ASCII.GetString(data, at, nameLength);
                int length = data[at + 14] | ((data[at + 15] & 0x7F) << 8);
                files.Add(new DiskFile(name, length, (data[at + 15] & 0x80) != 0, data[at + 13]));
            }
        }
        return files;
    }

    /// <summary>Free bytes (free sectors * 256).</summary>
    public int FreeBytes => Enumerable.Range(3, 253).Count(s => Fat(s) == 0) * SectorSize;

    /// <summary>A file's contents, following its chain.</summary>
    public byte[] Read(string name)
    {
        var file = Files().Single(f => f.Name == name);
        var bytes = new List<byte>();
        int sector = file.FirstSector;
        int left = file.Length;
        while (left > 0)
        {
            if (sector < 3) throw new InvalidDataException($"chain of {name} ends early");
            int count = Math.Min(left, SectorSize);
            bytes.AddRange(data.AsSpan(sector * SectorSize, count).ToArray());
            left -= count;
            sector = Fat(sector);
        }
        if (file.Length > 0 && sector != 1) throw new InvalidDataException($"chain of {name} does not end with 1");
        return bytes.ToArray();
    }

    /// <summary>Adds a file (the name must be new).</summary>
    public void Write(string name, byte[] contents, bool executable)
    {
        if (contents.Length > 0x7FFF) throw new ArgumentException("too long");
        int entry = -1;
        for (int i = 0; i < 32 && entry < 0; i++)
        {
            int at = SectorSize + i * 16;
            if (data[at] == 0) entry = at;
        }
        if (entry < 0) throw new InvalidOperationException("directory full");
        int first = 0, previous = 0;
        for (int offset = 0; offset < contents.Length; offset += SectorSize)
        {
            int sector = Enumerable.Range(3, 253).First(s => Fat(s) == 0);
            data[sector] = 1;
            if (previous == 0) first = sector; else data[previous] = (byte)sector;
            previous = sector;
            int count = Math.Min(SectorSize, contents.Length - offset);
            Array.Copy(contents, offset, data, sector * SectorSize, count);
        }
        Array.Clear(data, entry, 16);
        Encoding.ASCII.GetBytes(name).CopyTo(data, entry);
        data[entry + 13] = (byte)first;
        data[entry + 14] = (byte)contents.Length;
        data[entry + 15] = (byte)((contents.Length >> 8) | (executable ? 0x80 : 0));
    }

    /// <summary>
    /// Checks the file system's consistency: every chain is well formed, no sector is in two
    /// chains, and every allocated sector belongs to a file.
    /// </summary>
    public void Check()
    {
        if (data[0] != 'H' || data[1] != 'F' || data[2] != '1') throw new InvalidDataException("no signature");
        var owner = new Dictionary<int, string>();
        foreach (var file in Files())
        {
            int sector = file.FirstSector;
            int sectors = (file.Length + SectorSize - 1) / SectorSize;
            if (sectors == 0 && sector != 0) throw new InvalidDataException($"{file.Name}: empty file with a sector");
            for (int i = 0; i < sectors; i++)
            {
                if (sector < 3) throw new InvalidDataException($"{file.Name}: chain ends early");
                if (!owner.TryAdd(sector, file.Name)) throw new InvalidDataException($"sector {sector} in {file.Name} and {owner[sector]}");
                int next = Fat(sector);
                if (i == sectors - 1 && next != 1) throw new InvalidDataException($"{file.Name}: chain does not end with 1");
                sector = next;
            }
        }
        for (int s = 3; s < 256; s++)
        {
            if (Fat(s) != 0 && !owner.ContainsKey(s)) throw new InvalidDataException($"sector {s} allocated but in no file");
        }
    }
}
