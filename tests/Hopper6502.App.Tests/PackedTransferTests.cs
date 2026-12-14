using System.Text;

namespace Hopper6502.IdeTests;

/// <summary>The packed stream receive takes (PackedTransfer): LZSS, escapes, records.</summary>
public class PackedTransferTests
{
    private static byte[] Random(int length, int seed)
    {
        var data = new byte[length];
        new Random(seed).NextBytes(data);
        return data;
    }

    private static byte[] Unpack(byte[] packed, int size) => PackedTransfer.Unpack(((IEnumerable<byte>)packed).GetEnumerator(), size)!;

    public static IEnumerable<object[]> Samples()
    {
        yield return new object[] { "empty", Array.Empty<byte>() };
        yield return new object[] { "one byte", new byte[] { 0x41 } };
        yield return new object[] { "every byte value", Enumerable.Range(0, 256).Select(i => (byte)i).ToArray() };
        yield return new object[] { "every byte value, twice down", Enumerable.Range(0, 512).Select(i => (byte)(255 - i % 256)).ToArray() };
        yield return new object[] { "the escaped bytes", Enumerable.Repeat(new byte[] { 0x03, 0x04, 0x10, 0x11, 0x13 }, 400).SelectMany(b => b).ToArray() };
        yield return new object[] { "one byte repeated", Enumerable.Repeat((byte)0x10, 5000).ToArray() };
        yield return new object[] { "random, the largest file", Random(UsrFiles.MaxFileSize, 1) };
        yield return new object[] { "text", Encoding.ASCII.GetBytes(string.Concat(Enumerable.Range(0, 2000).Select(i => $"line {i % 37}: LDA #0x{i % 256:X2}\n"))) };
        yield return new object[] { "64K", Random(0x10000, 2).Take(0xFFFF).ToArray() };
    }

    [Theory]
    [MemberData(nameof(Samples))]
    public void PackAndUnpackRoundTrip(string name, byte[] data)
    {
        byte[] packed = PackedTransfer.Pack(data);
        Assert.Equal(data, Unpack(packed, data.Length));
        Assert.True(packed.Length <= data.Length + (data.Length + 7) / 8, name);   // at worst a flag byte per 8 literals
        var stream = PackedTransfer.Stream(new[] { new PackedFile("/usr/a", 0x80, data) });
        var back = Assert.Single(PackedTransfer.Read(stream));
        Assert.Equal(("/usr/a", (byte)0x80), (back.Path, back.Flags));
        Assert.Equal(data, back.Data);
    }

    [Fact]
    public void MatchesReachTheWholeWindowAndEveryLength()
    {
        // a block, 4096 bytes on, again: one match at the furthest distance; then runs of every length
        var block = Random(18, 3);
        var data = block.Concat(Random(4096 - 18, 4)).Concat(block).ToList();
        for (int length = 1; length <= 40; length++) data.AddRange(Enumerable.Repeat((byte)length, length));
        byte[] packed = PackedTransfer.Pack(data.ToArray());
        Assert.Equal(data, Unpack(packed, data.Count));
        Assert.True(packed.Length < data.Count * 9 / 8);
    }

    [Fact]
    public void SourceTextPacksToLessThanHalf()
    {
        var files = UsrFiles.Find();
        long raw = files.Sum(f => f.Data.Length);
        long packed = files.Sum(f => PackedTransfer.Pack(f.Data).Length);
        Assert.True(packed * 2 < raw, $"{packed:N0} of {raw:N0}");
    }

    [Fact]
    public void TheLineNeverCarriesCtrlCXonXoffOrTheEndInsideTheStream()
    {
        var all = Enumerable.Range(0, 256).Select(i => (byte)i).ToArray();
        byte[] line = PackedTransfer.Stream(new[] { new PackedFile("/a", 0, all), new PackedFile("/b", 0, Random(3000, 5)) });
        Assert.Equal(PackedTransfer.End, line[^1]);
        Assert.DoesNotContain(line[..^1], b => b is 0x03 or 0x04 or 0x11 or 0x13);
        // each escape is followed by an escaped byte XOR 0x20
        for (int i = 0; i < line.Length - 1; i++)
        {
            if (line[i] != PackedTransfer.Escape) continue;
            Assert.True(PackedTransfer.MustEscape((byte)(line[i + 1] ^ PackedTransfer.EscapeXor)));
            i++;
        }
        Assert.Equal(new byte[] { 0x41, 0x10, 0x23, 0x10, 0x24, 0x10, 0x30, 0x10, 0x31, 0x10, 0x33, 0x12 },
            PackedTransfer.Escaped(new byte[] { 0x41, 0x03, 0x04, 0x10, 0x11, 0x13, 0x12 }));
    }

    [Fact]
    public void ARecordHoldsFlagsPathSizeAndCrc()
    {
        byte[] record = PackedTransfer.Record(new PackedFile("/x", 0x80, "123456789"u8.ToArray()));
        Assert.Equal(new byte[] { 0x80, (byte)'/', (byte)'x', 0, 9, 0, 0xC3, 0x31 }, record[..8]);   // CRC-16/XMODEM of "123456789" is 0x31C3
        Assert.Equal(0, PackedTransfer.Stream(Array.Empty<PackedFile>()).Length - 1);
        Assert.Throws<ArgumentException>(() => PackedTransfer.Record(new PackedFile("", 0, new byte[1])));
        Assert.Throws<ArgumentException>(() => PackedTransfer.Record(new PackedFile(new string('a', PackedTransfer.MaxPath + 1), 0, new byte[1])));
    }

    [Fact]
    public void ReadRejectsDamagedStreams()
    {
        byte[] good = PackedTransfer.Stream(new[] { new PackedFile("/a", 0, Encoding.ASCII.GetBytes("hello, hello, hello")) });
        Assert.Throws<InvalidDataException>(() => PackedTransfer.Read(good[..^1]));                  // no end
        Assert.Throws<InvalidDataException>(() => PackedTransfer.Read(good[..6].Append(PackedTransfer.End).ToArray()));   // cut short
        var flipped = (byte[])good.Clone();
        flipped[^2] ^= 0x01;                                                                         // the data damaged: the CRC fails
        Assert.Throws<InvalidDataException>(() => PackedTransfer.Read(flipped));
        // a match that reaches before the file's start
        Assert.Null(PackedTransfer.Unpack(((IEnumerable<byte>)new byte[] { 0x01, 0x05, 0x00 }).GetEnumerator(), 3));
    }
}
