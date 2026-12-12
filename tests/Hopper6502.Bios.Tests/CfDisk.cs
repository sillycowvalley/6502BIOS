using System.Text;

namespace Hopper6502.Bios.Tests;

/// <summary>A file on the card.</summary>
public sealed record DiskFile(string Name, int Length, bool Executable, int FirstSector);

/// <summary>
/// The v2 board's CompactFlash file system (Docs/FileSystem.md) read and written directly in the
/// card's image, to set up and check tests without going through the console.
/// </summary>
public sealed class CfDisk
{
    public const int SectorSize = 512;
    public const int FirstData = 273;
    public const int DirSector = 257;
    public const int Entries = 256;
    public const int EndOfChain = 0xFFFF;

    private readonly byte[] image;

    public CfDisk(byte[] cardImage) { image = cardImage; }

    private int Word(int at) => image[at] | image[at + 1] << 8;

    private void SetWord(int at, int value)
    {
        image[at] = (byte)value;
        image[at + 1] = (byte)(value >> 8);
    }

    /// <summary>Sectors in the volume (header bytes 3-4).</summary>
    public int Volume => Word(3);

    /// <summary>Free sectors recorded in the header.</summary>
    public int HeaderFree => Word(5);

    /// <summary>The next-free hint in the header.</summary>
    public int Hint => Word(7);

    /// <summary>The first sector of a save in progress (0: none).</summary>
    public int Pending
    {
        get => Word(9);
        set => SetWord(9, value);
    }

    /// <summary>A sector's allocation table entry.</summary>
    public int Table(int sector) => Word(SectorSize + sector * 2);

    public void SetTable(int sector, int value) => SetWord(SectorSize + sector * 2, value);

    /// <summary>Writes an empty file system over the whole card, as FORMAT does.</summary>
    public void Format()
    {
        int volume = Math.Min(65535, image.Length / SectorSize);
        Array.Clear(image, 0, (DirSector + 16) * SectorSize);
        image[0] = (byte)'H';
        image[1] = (byte)'F';
        image[2] = (byte)'2';
        SetWord(3, volume);
        SetWord(5, volume - FirstData);
        SetWord(7, FirstData);
        SetWord(9, 0);
        for (int s = 0; s < 65536; s++)
        {
            if (s < FirstData || s >= volume) SetTable(s, EndOfChain);
        }
    }

    private int EntryAt(int index) => DirSector * SectorSize + index * 32;

    /// <summary>The files in directory order.</summary>
    public List<DiskFile> Files()
    {
        var files = new List<DiskFile>();
        for (int e = 0; e < Entries; e++)
        {
            int at = EntryAt(e);
            if (image[at] == 0) continue;
            int nameLength = 0;
            while (nameLength < 16 && image[at + nameLength] != 0) nameLength++;
            string name = Encoding.ASCII.GetString(image, at, nameLength);
            int length = image[at + 19] | image[at + 20] << 8 | image[at + 21] << 16;
            files.Add(new DiskFile(name, length, (image[at + 16] & 0x80) != 0, Word(at + 17)));
        }
        return files;
    }

    /// <summary>Free bytes according to the table (free sectors * 512).</summary>
    public long FreeBytes => (long)FreeSectors * SectorSize;

    /// <summary>Free sectors according to the table.</summary>
    public int FreeSectors => Enumerable.Range(FirstData, Volume - FirstData).Count(s => Table(s) == 0);

    /// <summary>A file's contents, following its chain.</summary>
    public byte[] Read(string name)
    {
        var file = Files().Single(f => f.Name == name);
        var bytes = new List<byte>();
        int sector = file.FirstSector;
        int left = file.Length;
        while (left > 0)
        {
            if (sector < FirstData || sector >= Volume) throw new InvalidDataException($"chain of {name} ends early");
            int count = Math.Min(left, SectorSize);
            bytes.AddRange(image.AsSpan(sector * SectorSize, count).ToArray());
            left -= count;
            if (left > 0) sector = Table(sector);
        }
        if (file.Length > 0 && Table(sector) != EndOfChain) throw new InvalidDataException($"chain of {name} does not end with 0xFFFF");
        return bytes.ToArray();
    }

    /// <summary>Adds a file (the name must be new). Sectors are taken from the hint upwards, as the BIOS does.</summary>
    public void Write(string name, byte[] contents, bool executable)
    {
        int entry = Enumerable.Range(0, Entries).First(e => image[EntryAt(e)] == 0);
        int first = 0, previous = 0, hint = Hint;
        for (int offset = 0; offset < contents.Length; offset += SectorSize)
        {
            int sector = hint;
            while (Table(sector) != 0) sector++;
            hint = sector + 1;
            SetTable(sector, EndOfChain);
            if (previous == 0) first = sector; else SetTable(previous, sector);
            previous = sector;
            int count = Math.Min(SectorSize, contents.Length - offset);
            Array.Copy(contents, offset, image, sector * SectorSize, count);
            SetWord(5, HeaderFree - 1);
        }
        SetWord(7, hint);
        int at = EntryAt(entry);
        Array.Clear(image, at, 32);
        Encoding.ASCII.GetBytes(name).CopyTo(image, at);
        image[at + 16] = (byte)(executable ? 0x80 : 0);
        SetWord(at + 17, first);
        image[at + 19] = (byte)contents.Length;
        image[at + 20] = (byte)(contents.Length >> 8);
        image[at + 21] = (byte)(contents.Length >> 16);
    }

    /// <summary>
    /// Checks the file system's consistency: every chain is well formed, no sector is in two
    /// chains, every allocated sector belongs to a file, the header's free count matches the
    /// table and no save is left in progress.
    /// </summary>
    public void Check()
    {
        if (image[0] != 'H' || image[1] != 'F' || image[2] != '2') throw new InvalidDataException("no signature");
        if (Pending != 0) throw new InvalidDataException($"a save in progress is recorded (sector {Pending})");
        var owner = new Dictionary<int, string>();
        foreach (var file in Files())
        {
            int sector = file.FirstSector;
            int sectors = (file.Length + SectorSize - 1) / SectorSize;
            if (sectors == 0 && sector != 0) throw new InvalidDataException($"{file.Name}: empty file with a sector");
            for (int i = 0; i < sectors; i++)
            {
                if (sector < FirstData || sector >= Volume) throw new InvalidDataException($"{file.Name}: chain ends early");
                if (!owner.TryAdd(sector, file.Name)) throw new InvalidDataException($"sector {sector} in {file.Name} and {owner[sector]}");
                int next = Table(sector);
                if (i == sectors - 1 && next != EndOfChain) throw new InvalidDataException($"{file.Name}: chain does not end with 0xFFFF");
                sector = next;
            }
        }
        for (int s = FirstData; s < Volume; s++)
        {
            if (Table(s) != 0 && !owner.ContainsKey(s)) throw new InvalidDataException($"sector {s} allocated but in no file");
        }
        for (int s = 0; s < 65536; s++)
        {
            if ((s < FirstData || s >= Volume) && Table(s) != EndOfChain) throw new InvalidDataException($"reserved sector {s} not marked");
        }
        if (HeaderFree != FreeSectors) throw new InvalidDataException($"header says {HeaderFree} free sectors, the table {FreeSectors}");
    }
}
