using System.Text;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// A file (or folder) on the disk: its name, its path from the root ("/bin/ls"), length,
/// executable flag, first sector, and its entry number.
/// </summary>
public sealed record DiskFile(string Name, int Length, bool Executable, int FirstSector, string Path = "", bool Folder = false, int Entry = 0);

/// <summary>
/// The v2 board's CompactFlash file system (HF4, Docs/FileSystem.md) read and written directly in
/// the card's image, to set up and check tests without going through the console. Paths use '/';
/// a path without one is in the root.
/// </summary>
public sealed class CfDisk
{
    public const int SectorSize = 512;
    public const int FirstData = 321;
    public const int DirSector = 257;
    public const int DirSectors = 64;
    public const int Entries = 1024;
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

    /// <summary>One past the highest directory entry ever used (header bytes 11-12).</summary>
    public int DirEnd => Word(11);

    /// <summary>A sector's allocation table entry.</summary>
    public int Table(int sector) => Word(SectorSize + sector * 2);

    public void SetTable(int sector, int value) => SetWord(SectorSize + sector * 2, value);

    /// <summary>Writes an empty file system over the whole card with the folder /bin, as FORMAT does.</summary>
    public void Format()
    {
        int volume = Math.Min(65535, image.Length / SectorSize);
        Array.Clear(image, 0, (DirSector + DirSectors) * SectorSize);
        image[0] = (byte)'H';
        image[1] = (byte)'F';
        image[2] = (byte)'4';
        SetWord(3, volume);
        SetWord(5, volume - FirstData);
        SetWord(7, FirstData);
        SetWord(9, 0);
        SetWord(11, 0);
        for (int s = 0; s < 65536; s++)
        {
            if (s < FirstData || s >= volume) SetTable(s, EndOfChain);
        }
        MakeFolder("bin");
    }

    private int EntryAt(int index) => DirSector * SectorSize + index * 32;

    private string NameAt(int at)
    {
        int nameLength = 0;
        while (nameLength < 16 && image[at + nameLength] != 0) nameLength++;
        return Encoding.ASCII.GetString(image, at, nameLength);
    }

    /// <summary>Every used entry, files and folders, in directory order.</summary>
    public List<DiskFile> AllEntries()
    {
        var all = new List<DiskFile>();
        for (int e = 0; e < Entries; e++)
        {
            int at = EntryAt(e);
            if (image[at] == 0) continue;
            int length = image[at + 21] | image[at + 22] << 8 | image[at + 23] << 16;
            all.Add(new DiskFile(NameAt(at), length, (image[at + 16] & 0x80) != 0, Word(at + 19),
                PathOf(e), (image[at + 16] & 0x40) != 0, e));
        }
        return all;
    }

    /// <summary>An entry's path from the root.</summary>
    public string PathOf(int entry)
    {
        var parts = new List<string>();
        for (int e = entry, guard = 0; guard < 64; guard++)
        {
            int at = EntryAt(e);
            parts.Insert(0, NameAt(at));
            int parent = Word(at + 17);
            if (parent == 0) break;
            e = parent - 1;
        }
        return "/" + string.Join("/", parts);
    }

    /// <summary>The files (not folders) in the root, in directory order.</summary>
    public List<DiskFile> Files() => AllEntries().Where(f => !f.Folder && f.Path == "/" + f.Name).ToList();

    /// <summary>Every file (not folder) on the disk, with its path.</summary>
    public List<DiskFile> AllFiles() => AllEntries().Where(f => !f.Folder).ToList();

    /// <summary>Every folder, with its path.</summary>
    public List<DiskFile> Folders() => AllEntries().Where(f => f.Folder).ToList();

    /// <summary>The folder number of a path's folder part ("bin/ls" gives /bin's), and its last part.</summary>
    private (int Parent, string Name) Resolve(string path)
    {
        var parts = path.Trim('/').Split('/');
        int parent = 0;
        for (int i = 0; i < parts.Length - 1; i++)
        {
            var folder = AllEntries().Single(f => f.Folder && f.Name == parts[i] && ParentOf(f.Entry) == parent);
            parent = folder.Entry + 1;
        }
        return (parent, parts[^1]);
    }

    private int ParentOf(int entry) => Word(EntryAt(entry) + 17);

    private DiskFile Find(string path)
    {
        var (parent, name) = Resolve(path);
        return AllEntries().Single(f => f.Name == name && ParentOf(f.Entry) == parent);
    }

    /// <summary>Free bytes according to the table (free sectors * 512).</summary>
    public long FreeBytes => (long)FreeSectors * SectorSize;

    /// <summary>Free sectors according to the table.</summary>
    public int FreeSectors => Enumerable.Range(FirstData, Volume - FirstData).Count(s => Table(s) == 0);

    /// <summary>A file's contents, following its chain.</summary>
    public byte[] Read(string name)
    {
        var file = Find(name);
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

    /// <summary>Makes a folder (the path must be new; its folders must exist).</summary>
    public void MakeFolder(string path)
    {
        var (parent, name) = Resolve(path);
        int at = NewEntry();
        Encoding.ASCII.GetBytes(name).CopyTo(image, at);
        image[at + 16] = 0x40;
        SetWord(at + 17, parent);
    }

    /// <summary>A free entry, cleared, with the directory's end moved past it. Returns its offset.</summary>
    private int NewEntry()
    {
        int entry = Enumerable.Range(0, Entries).First(e => image[EntryAt(e)] == 0);
        if (entry >= DirEnd) SetWord(11, entry + 1);
        int at = EntryAt(entry);
        Array.Clear(image, at, 32);
        return at;
    }

    /// <summary>Adds a file (the path must be new; its folders must exist). Sectors are taken from the hint upwards, as the BIOS does.</summary>
    public void Write(string name, byte[] contents, bool executable) => Write(name, contents, (byte)(executable ? 0x80 : 0));

    /// <summary>Adds a file with its flags (0x80 a program, 0x20 a VM program).</summary>
    public void Write(string name, byte[] contents, byte flags)
    {
        var (parent, last) = Resolve(name);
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
        int at = NewEntry();
        Encoding.ASCII.GetBytes(last).CopyTo(image, at);
        image[at + 16] = flags;
        SetWord(at + 17, parent);
        SetWord(at + 19, first);
        image[at + 21] = (byte)contents.Length;
        image[at + 22] = (byte)(contents.Length >> 8);
        image[at + 23] = (byte)(contents.Length >> 16);
    }

    /// <summary>
    /// Checks the file system's consistency: every chain is well formed, no sector is in two
    /// chains, every allocated sector belongs to a file, the header's free count matches the
    /// table and no save is left in progress.
    /// </summary>
    /// <param name="lostSectors">After a power cut while a file was replaced: sectors may be in no file, and the
    /// header may count fewer free sectors than the table has (never more).</param>
    public void Check(bool lostSectors = false)
    {
        if (image[0] != 'H' || image[1] != 'F' || image[2] != '4') throw new InvalidDataException("no signature");
        if (Pending != 0) throw new InvalidDataException($"a save in progress is recorded (sector {Pending})");
        var owner = new Dictionary<int, string>();
        foreach (var entry in AllEntries())
        {
            if (entry.Entry >= DirEnd) throw new InvalidDataException($"{entry.Path}: entry {entry.Entry} past the directory's end {DirEnd}");
            int parent = ParentOf(entry.Entry);
            if (parent != 0 && (parent > Entries || (image[EntryAt(parent - 1) + 16] & 0x40) == 0 || image[EntryAt(parent - 1)] == 0))
                throw new InvalidDataException($"{entry.Path}: its folder (entry {parent - 1}) is not a folder");
            if (entry.Folder && (entry.Length != 0 || entry.FirstSector != 0)) throw new InvalidDataException($"{entry.Path}: a folder with data");
        }
        foreach (var file in AllFiles())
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
            if (!lostSectors && Table(s) != 0 && !owner.ContainsKey(s)) throw new InvalidDataException($"sector {s} allocated but in no file");
        }
        for (int s = 0; s < 65536; s++)
        {
            if ((s < FirstData || s >= Volume) && Table(s) != EndOfChain) throw new InvalidDataException($"reserved sector {s} not marked");
        }
        if (lostSectors ? HeaderFree > FreeSectors : HeaderFree != FreeSectors) throw new InvalidDataException($"header says {HeaderFree} free sectors, the table {FreeSectors}");
    }
}
