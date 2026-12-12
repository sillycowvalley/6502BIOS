using System.Text;

namespace Hopper6502;

/// <summary>
/// Writes the v2 BIOS's CompactFlash file system (HF4, Docs/FileSystem.md) straight into a card
/// image, as the BIOS's <c>format</c> and saves would: used to give a blank emulated card a file
/// system with <c>/bin</c> already filled. Paths use '/' and start at the root. UI-free.
/// </summary>
public sealed class CardWriter
{
    public const int SectorSize = 512;
    private const int FirstData = 321;
    private const int DirSector = 257;
    private const int Entries = 1024;
    private const int EndOfChain = 0xFFFF;
    private const byte FolderFlag = 0x40;

    private readonly byte[] image;

    /// <summary>Works on the card image in place.</summary>
    public CardWriter(byte[] cardImage)
    {
        if (cardImage.Length < (FirstData + 1) * SectorSize) throw new ArgumentException("The card is too small for a file system.");
        image = cardImage;
    }

    /// <summary>The executable flag: a program.</summary>
    public const byte Executable = 0x80;

    /// <summary>The VM flag: a Hopper VM program.</summary>
    public const byte VMProgram = 0x20;

    private int Volume => Word(3);

    private int Word(int at) => image[at] | image[at + 1] << 8;

    private void SetWord(int at, int value)
    {
        image[at] = (byte)value;
        image[at + 1] = (byte)(value >> 8);
    }

    private int Table(int sector) => Word(SectorSize + sector * 2);

    private void SetTable(int sector, int value) => SetWord(SectorSize + sector * 2, value);

    private static int EntryAt(int index) => DirSector * SectorSize + index * 32;

    /// <summary>Writes an empty file system over the card with the folder /bin, as the BIOS's format does.</summary>
    public void Format()
    {
        int volume = Math.Min(65535, image.Length / SectorSize);
        Array.Clear(image, 0, FirstData * SectorSize);
        "HF4"u8.ToArray().CopyTo(image, 0);
        SetWord(3, volume);
        SetWord(5, volume - FirstData);
        SetWord(7, FirstData);
        for (int s = 0; s < 65536; s++)
        {
            if (s < FirstData || s >= volume) SetTable(s, EndOfChain);
        }
        MakeFolder("/bin");
    }

    /// <summary>Makes a folder; the folder it goes in must exist.</summary>
    public void MakeFolder(string path)
    {
        var (parent, name) = Resolve(path);
        NewEntry(name, FolderFlag, parent, 0, 0);
    }

    /// <summary>Adds a file with its flags (<see cref="Executable"/>, <see cref="VMProgram"/> or 0); its folder must exist and the name be new.</summary>
    public void Write(string path, byte[] contents, byte flags)
    {
        var (parent, name) = Resolve(path);
        if (Find(name, parent) >= 0) throw new InvalidOperationException($"{path} is on the card already.");
        int first = 0, previous = 0, hint = Word(7);
        for (int offset = 0; offset < contents.Length; offset += SectorSize)
        {
            int sector = hint;
            while (sector < Volume && Table(sector) != 0) sector++;
            if (sector >= Volume) throw new InvalidOperationException("The card is full.");
            hint = sector + 1;
            SetTable(sector, EndOfChain);
            if (previous == 0) first = sector; else SetTable(previous, sector);
            previous = sector;
            Array.Copy(contents, offset, image, sector * SectorSize, Math.Min(SectorSize, contents.Length - offset));
            SetWord(5, Word(5) - 1);
        }
        SetWord(7, hint);
        NewEntry(name, flags, parent, first, contents.Length);
    }

    private void NewEntry(string name, byte flags, int parent, int first, int length)
    {
        if (name.Length is 0 or > 15) throw new ArgumentException($"'{name}' is not a name the BIOS takes (1-15 characters).");
        int entry = Enumerable.Range(0, Entries).FirstOrDefault(e => image[EntryAt(e)] == 0, -1);
        if (entry < 0) throw new InvalidOperationException("The directory is full.");
        if (entry >= Word(11)) SetWord(11, entry + 1);
        int at = EntryAt(entry);
        Array.Clear(image, at, 32);
        Encoding.ASCII.GetBytes(name).CopyTo(image, at);
        image[at + 16] = flags;
        SetWord(at + 17, parent);
        SetWord(at + 19, first);
        image[at + 21] = (byte)length;
        image[at + 22] = (byte)(length >> 8);
        image[at + 23] = (byte)(length >> 16);
    }

    /// <summary>The entry of a name in a folder (its number + 1; 0 the root), or -1.</summary>
    private int Find(string name, int parent)
    {
        byte[] wanted = Encoding.ASCII.GetBytes(name);
        for (int e = 0; e < Word(11); e++)
        {
            int at = EntryAt(e);
            if (image[at] == 0 || Word(at + 17) != parent) continue;
            if ((wanted.Length == 16 || image[at + wanted.Length] == 0) && image.AsSpan(at, wanted.Length).SequenceEqual(wanted)) return e;
        }
        return -1;
    }

    /// <summary>A path's folder (its entry number + 1; 0 the root) and its last part.</summary>
    private (int Parent, string Name) Resolve(string path)
    {
        var parts = path.Trim('/').Split('/');
        int parent = 0;
        foreach (string folder in parts[..^1])
        {
            int entry = Find(folder, parent);
            if (entry < 0 || (image[EntryAt(entry) + 16] & FolderFlag) == 0) throw new InvalidOperationException($"No folder {folder} on the card for {path}.");
            parent = entry + 1;
        }
        return (parent, parts[^1]);
    }
}
