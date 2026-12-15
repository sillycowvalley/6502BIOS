namespace Hopper6502.Bios.Tests;

/// <summary>
/// A Hopper program's line map, NAME.hsm, as hasm -g writes it (Applets/Hopper/VM/Map.asm): 'H' 'M'
/// 1, the files' count, each file (its length, its characters), the entries' count (2), then each
/// entry: its image offset (2), its file, its line (2). An entry holds until the next one's offset;
/// file 255 is no line.
/// </summary>
public sealed class LineMap
{
    public List<string> Files { get; } = new();
    public List<(int Offset, int File, int Line)> Entries { get; } = new();

    public static LineMap Read(byte[] data)
    {
        Assert.Equal((byte)'H', data[0]);
        Assert.Equal((byte)'M', data[1]);
        Assert.Equal(1, data[2]);
        var map = new LineMap();
        int at = 4;
        for (int i = 0; i < data[3]; i++)
        {
            int length = data[at++];
            map.Files.Add(System.Text.Encoding.ASCII.GetString(data, at, length));
            at += length;
        }
        int count = data[at] | data[at + 1] << 8;
        at += 2;
        for (int i = 0; i < count; i++, at += 5)
            map.Entries.Add((data[at] | data[at + 1] << 8, data[at + 2], data[at + 3] | data[at + 4] << 8));
        Assert.Equal(data.Length, at);
        return map;
    }

    /// <summary>The file and line of the instruction at the offset; null for none.</summary>
    public (string File, int Line)? At(int offset)
    {
        (int Offset, int File, int Line)? found = null;
        foreach (var e in Entries)
        {
            if (e.Offset > offset) break;
            found = e;
        }
        if (found is not { } f || f.File == 255) return null;
        return (Files[f.File], f.Line);
    }
}
