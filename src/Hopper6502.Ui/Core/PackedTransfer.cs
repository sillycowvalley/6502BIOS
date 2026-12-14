using System.Text;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>A file for the board's <c>receive</c> stream: its path there, its flags (EndSave's) and its bytes.</summary>
public sealed record PackedFile(string Path, byte Flags, byte[] Data);

/// <summary>
/// The stream that <c>/bin/receive</c> takes with no argument (Applets/Tools/receive.asm,
/// Docs/IDE.md#the-transfer-format): files packed with LZSS, each with its flags, path, size and
/// CRC-16, escaped so the line stays clear of Ctrl+C, XON and XOFF, and ended by a raw 0x04.
/// Also the reverse (<see cref="Read"/>), as the board decodes it, for tests. UI-free.
/// </summary>
public static class PackedTransfer
{
    /// <summary>Ends the stream; never raw inside it.</summary>
    public const byte End = 0x04;

    /// <summary>Sent before a byte that may not go raw; the byte follows XOR <see cref="EscapeXor"/>.</summary>
    public const byte Escape = 0x10;

    public const byte EscapeXor = 0x20;

    /// <summary>LZSS: the furthest a match reaches back, and its shortest and longest length.</summary>
    public const int Window = 4096, MinMatch = 3, MaxMatch = 18;

    /// <summary>The longest path receive takes.</summary>
    public const int MaxPath = 126;

    /// <summary>True for the bytes that go escaped: Ctrl+C, the end, the escape, XON and XOFF.</summary>
    public static bool MustEscape(byte b) => b is 0x03 or End or Escape or 0x11 or 0x13;

    /// <summary>The whole stream for some files, ready for the line (its 0x04 included).</summary>
    public static byte[] Stream(IEnumerable<PackedFile> files)
    {
        var line = new List<byte>();
        foreach (var file in files) line.AddRange(Escaped(Record(file)));
        line.Add(End);
        return line.ToArray();
    }

    /// <summary>One file's record before escaping: flags, path and 0, size, CRC, packed bytes.</summary>
    public static byte[] Record(PackedFile file)
    {
        byte[] path = Encoding.ASCII.GetBytes(file.Path);
        if (path.Length == 0 || path.Length > MaxPath || path.Contains((byte)0))
            throw new ArgumentException($"receive cannot take the path \"{file.Path}\".");
        if (file.Data.Length > 0xFFFF) throw new ArgumentException($"{file.Path} is too big for receive.");
        var record = new List<byte> { file.Flags };
        record.AddRange(path);
        record.Add(0);
        ushort crc = Xmodem.Crc(file.Data);
        record.AddRange(new[] { (byte)file.Data.Length, (byte)(file.Data.Length >> 8), (byte)crc, (byte)(crc >> 8) });
        record.AddRange(Pack(file.Data));
        return record.ToArray();
    }

    /// <summary>Bytes as they go on the line: each that may not go raw as 0x10 and itself XOR 0x20.</summary>
    public static byte[] Escaped(byte[] bytes)
    {
        var line = new List<byte>(bytes.Length + bytes.Length / 32);
        foreach (byte b in bytes)
        {
            if (MustEscape(b))
            {
                line.Add(Escape);
                line.Add((byte)(b ^ EscapeXor));
            }
            else line.Add(b);
        }
        return line.ToArray();
    }

    /// <summary>
    /// LZSS: a flag byte before each 8 items (bit 0 first; 1 = a match), a literal as itself and a
    /// match as two bytes, the distance back less one (1-4096: its low 8 bits, then its high 4 bits
    /// over the length less 3, 3-18). Greedy, looking one byte ahead for a longer match.
    /// </summary>
    public static byte[] Pack(byte[] data)
    {
        var output = new List<byte>(data.Length / 2 + 16);
        var chains = new Dictionary<int, List<int>>();
        int flagAt = -1, items = 8;

        void Item(bool match)
        {
            if (items == 8)
            {
                flagAt = output.Count;
                output.Add(0);
                items = 0;
            }
            if (match) output[flagAt] |= (byte)(1 << items);
            items++;
        }

        int Key(int at) => data[at] | data[at + 1] << 8 | data[at + 2] << 16;

        void Add(int at)
        {
            if (at + MinMatch > data.Length) return;
            int key = Key(at);
            if (!chains.TryGetValue(key, out var list)) chains[key] = list = new List<int>();
            list.Add(at);
        }

        (int Length, int Distance) Best(int at)
        {
            if (at + MinMatch > data.Length || !chains.TryGetValue(Key(at), out var list)) return (0, 0);
            int bestLength = 0, bestDistance = 0;
            for (int k = list.Count - 1, tries = 0; k >= 0 && tries < 512; k--, tries++)
            {
                int from = list[k];
                if (at - from > Window) break;
                int length = 0;
                while (length < MaxMatch && at + length < data.Length && data[from + length] == data[at + length]) length++;
                if (length > bestLength)
                {
                    bestLength = length;
                    bestDistance = at - from;
                    if (length == MaxMatch) break;
                }
            }
            return (bestLength, bestDistance);
        }

        int i = 0;
        while (i < data.Length)
        {
            var (length, distance) = Best(i);
            if (length >= MinMatch)
            {
                Add(i);
                if (Best(i + 1).Length > length)          // better to take this byte as it is
                {
                    Item(false);
                    output.Add(data[i]);
                    i++;
                    continue;
                }
                Item(true);
                output.Add((byte)(distance - 1));
                output.Add((byte)(((distance - 1) >> 8) << 4 | (length - MinMatch)));
                for (int k = 1; k < length; k++) Add(i + k);
                i += length;
            }
            else
            {
                Add(i);
                Item(false);
                output.Add(data[i]);
                i++;
            }
        }
        return output.ToArray();
    }

    /// <summary>Undoes <see cref="Pack"/> for a file of <paramref name="size"/> bytes, as receive does; null if the bytes do not make one.</summary>
    public static byte[]? Unpack(IEnumerator<byte> packed, int size)
    {
        var data = new byte[size];
        int done = 0, flags = 0, left = 0;
        while (done < size)
        {
            if (left == 0)
            {
                if (!packed.MoveNext()) return null;
                flags = packed.Current;
                left = 8;
            }
            left--;
            bool match = (flags & 1) != 0;
            flags >>= 1;
            if (!packed.MoveNext()) return null;
            if (!match)
            {
                data[done++] = packed.Current;
                continue;
            }
            int low = packed.Current;
            if (!packed.MoveNext()) return null;
            int distance = ((packed.Current >> 4) << 8 | low) + 1;
            int length = (packed.Current & 0x0F) + MinMatch;
            if (distance > done || length > size - done) return null;
            for (int k = 0; k < length; k++, done++) data[done] = data[done - distance];
        }
        return data;
    }

    /// <summary>
    /// Reads a stream as receive does: the files in it, in order. Throws if it is not a whole,
    /// correct stream (a bad escape, a missing end, a size or CRC that does not match).
    /// </summary>
    public static List<PackedFile> Read(byte[] line)
    {
        var files = new List<PackedFile>();
        int at = 0;
        bool Raw(out byte b)
        {
            b = 0;
            if (at >= line.Length) return false;
            b = line[at++];
            return true;
        }
        IEnumerable<byte> Unescaped()
        {
            while (Raw(out byte b))
            {
                if (b == End || b == 0x03) throw new InvalidDataException($"The stream is cut short at byte {at - 1}.");
                if (MustEscape(b) && b != Escape) throw new InvalidDataException($"A raw 0x{b:X2} at byte {at - 1}.");
                if (b == Escape)
                {
                    if (!Raw(out b) || !MustEscape((byte)(b ^ EscapeXor))) throw new InvalidDataException($"A bad escape at byte {at - 1}.");
                    b ^= EscapeXor;
                }
                yield return b;
            }
            throw new InvalidDataException("The stream has no end.");
        }
        while (true)
        {
            if (at >= line.Length) throw new InvalidDataException("The stream has no end.");
            if (line[at] == End)
            {
                if (at != line.Length - 1) throw new InvalidDataException("Bytes after the stream's end.");
                return files;
            }
            using var bytes = Unescaped().GetEnumerator();
            byte Next() => bytes.MoveNext() ? bytes.Current : throw new InvalidDataException("The stream is cut short.");
            byte flags = Next();
            var path = new StringBuilder();
            for (byte c = Next(); c != 0; c = Next()) path.Append((char)c);
            int size = Next() | Next() << 8;
            int crc = Next() | Next() << 8;
            byte[] data = Unpack(bytes, size) ?? throw new InvalidDataException($"{path}: the packed bytes do not make the file.");
            if (Xmodem.Crc(data) != crc) throw new InvalidDataException($"{path}: the CRC does not match.");
            files.Add(new PackedFile(path.ToString(), flags, data));
        }
    }
}
