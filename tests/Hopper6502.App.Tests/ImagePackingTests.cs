namespace Hopper6502.IdeTests;

/// <summary>Disk images packed as the browser keeps them: only the blocks in use.</summary>
public class ImagePackingTests
{
    [Fact]
    public void ACardKeepsOnlyItsUsedSectorsAndComesBackTheSame()
    {
        var card = new byte[32 * 1024 * 1024];
        card[0] = (byte)'H';
        card[1000] = 7;
        card[card.Length - 1] = 0x55;
        byte[] packed = ImagePacking.Pack(card);
        Assert.True(packed.Length < 2000);                                 // three sectors of 65536
        Assert.Equal(card, ImagePacking.Unpack(packed));
    }

    [Fact]
    public void AnErasedFlashIsBlankAsFF()
    {
        var flash = Enumerable.Repeat((byte)0xFF, 512 * 1024).ToArray();
        flash[600] = 0;
        byte[] packed = ImagePacking.Pack(flash);
        Assert.True(packed.Length < 600);
        Assert.Equal(flash, ImagePacking.Unpack(packed));
    }

    [Fact]
    public void AnImageNotAWholeNumberOfBlocksAndBadBytes()
    {
        var odd = new byte[1000];
        odd[999] = 1;
        Assert.Equal(odd, ImagePacking.Unpack(ImagePacking.Pack(odd)));
        Assert.Null(ImagePacking.Unpack(new byte[] { 1, 2 }));
    }
}
