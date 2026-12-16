namespace Hopper6502.Hopper;

/// <summary>
/// A Hopper VM program as it is saved on the card (with the BIOS's VM flag):
/// a 12-byte header, the image (constants and code, in the order the source gives them), then the
/// fixups. Every word is low byte first.
/// <code>
/// 0  'H' 'B'        magic
/// 2  version        1
/// 3  flags          bit 0: needs the float part (hvmf runs it; hvm hands it on)
/// 4  image size
/// 6  globals size   bytes of globals after the image, zeroed by the VM
/// 8  entry          the image offset where the program starts
/// 10 fixup count
/// 12 the image, then a word for each fixup: the image offset of a word that holds an image
///    offset, to which the VM adds the image's address as it loads the program
/// </code>
/// </summary>
public sealed class ProgramFile
{
    public const int HeaderSize = 12;
    public const byte Version = 1;

    public byte Flags { get; init; }
    public byte[] Image { get; init; } = Array.Empty<byte>();
    public int GlobalsSize { get; init; }
    public int Entry { get; init; }
    public IReadOnlyList<int> Fixups { get; init; } = Array.Empty<int>();

    /// <summary>The file's bytes.</summary>
    public byte[] ToBytes()
    {
        var bytes = new List<byte> { (byte)'H', (byte)'B', Version, Flags };
        Word(bytes, Image.Length);
        Word(bytes, GlobalsSize);
        Word(bytes, Entry);
        Word(bytes, Fixups.Count);
        bytes.AddRange(Image);
        foreach (int f in Fixups) Word(bytes, f);
        return bytes.ToArray();
    }

    /// <summary>Reads a file written by <see cref="ToBytes"/>.</summary>
    public static ProgramFile Parse(byte[] bytes)
    {
        if (bytes.Length < HeaderSize || bytes[0] != 'H' || bytes[1] != 'B' || bytes[2] != Version)
            throw new FormatException("not a Hopper VM program");
        int imageSize = Read(bytes, 4), count = Read(bytes, 10);
        var fixups = new int[count];
        for (int i = 0; i < count; i++) fixups[i] = Read(bytes, HeaderSize + imageSize + 2 * i);
        return new ProgramFile
        {
            Flags = bytes[3],
            Image = bytes[HeaderSize..(HeaderSize + imageSize)],
            GlobalsSize = Read(bytes, 6),
            Entry = Read(bytes, 8),
            Fixups = fixups,
        };
    }

    private static void Word(List<byte> bytes, int value)
    {
        bytes.Add((byte)value);
        bytes.Add((byte)(value >> 8));
    }

    private static int Read(byte[] bytes, int at) => bytes[at] | bytes[at + 1] << 8;
}
