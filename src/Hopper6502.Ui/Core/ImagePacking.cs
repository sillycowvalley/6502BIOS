namespace Hopper6502;

/// <summary>
/// A disk image (the card, the v3 flash) packed to keep: only its 512-byte blocks that are not
/// blank, so a 32 MB card with a few programs on it takes a few hundred KB. The browser keeps
/// images this way (ImageStore). UI-free.
/// </summary>
public static class ImagePacking
{
    private const int Block = 512;

    /// <summary>
    /// An image packed: its length (4 bytes), its blank byte (0x00 for a card, 0xFF for an erased
    /// flash: whichever more blocks are all of), then each block that is not all blank as its
    /// number (4 bytes) and its 512 bytes.
    /// </summary>
    public static byte[] Pack(byte[] image)
    {
        int blocks = (image.Length + Block - 1) / Block;
        int zero = 0, erased = 0;
        for (int b = 0; b < blocks; b++)
        {
            var block = BlockOf(image, b);
            if (!block.ContainsAnyExcept((byte)0x00)) zero++;
            else if (!block.ContainsAnyExcept((byte)0xFF)) erased++;
        }
        byte blank = erased > zero ? (byte)0xFF : (byte)0x00;
        using var packed = new MemoryStream();
        using var writer = new BinaryWriter(packed);
        writer.Write(image.Length);
        writer.Write(blank);
        for (int b = 0; b < blocks; b++)
        {
            var block = BlockOf(image, b);
            if (!block.ContainsAnyExcept(blank)) continue;
            writer.Write(b);
            writer.Write(block);
            if (block.Length < Block) writer.Write(new byte[Block - block.Length]);
        }
        writer.Flush();
        return packed.ToArray();
    }

    /// <summary>The image back from <see cref="Pack"/>, or null if the bytes are not one.</summary>
    public static byte[]? Unpack(byte[] packed)
    {
        if (packed.Length < 5) return null;
        int length = BitConverter.ToInt32(packed, 0);
        if (length < 0 || length > 256 * 1024 * 1024) return null;
        var image = new byte[length];
        if (packed[4] != 0) Array.Fill(image, packed[4]);
        for (int at = 5; at + 4 + Block <= packed.Length; at += 4 + Block)
        {
            int start = BitConverter.ToInt32(packed, at) * Block;
            if (start < 0 || start >= length) return null;
            packed.AsSpan(at + 4, Math.Min(Block, length - start)).CopyTo(image.AsSpan(start));
        }
        return image;
    }

    private static ReadOnlySpan<byte> BlockOf(byte[] image, int block) =>
        image.AsSpan(block * Block, Math.Min(Block, image.Length - block * Block));
}
