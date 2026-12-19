namespace Hopper6502.IdeTests;

public class RomImageTests
{
    [Fact]
    public void IntelHexRoundTrip()
    {
        var bios = TestPaths.BuildBios();
        var (image, origin) = RomImage.ParseIntelHex(bios.ToIntelHex());
        Assert.Equal(bios.Origin, origin);
        Assert.Equal(0x10000 - origin, image.Length);
        Assert.Equal(bios.Memory[origin..bios.End], image[..(bios.End - origin)]);
        Assert.Equal(bios.Memory[0xFFFA..], image[^6..]);
    }

    [Fact]
    public void BadRecordsAreRefused()
    {
        Assert.Throws<InvalidDataException>(() => RomImage.ParseIntelHex(":0100000001FF\r\n")); // bad checksum
        Assert.Throws<InvalidDataException>(() => RomImage.ParseIntelHex("hello"));
        Assert.Throws<InvalidDataException>(() => RomImage.ParseIntelHex(":00000001FF\r\n")); // no data
    }

    [Fact]
    public void LoadsABiosFromAsmOrHex()
    {
        var fromAsm = RomImage.Load(TestPaths.Bios);
        Assert.NotNull(fromAsm.Build);
        Assert.Equal(0xE000, fromAsm.Origin);

        string hex = Path.Combine(TestPaths.TempFolder(), "BIOS.hex");
        File.WriteAllText(hex, fromAsm.Build!.ToIntelHex());
        var fromHex = RomImage.Load(hex);
        Assert.Null(fromHex.Build);
        Assert.Equal(fromAsm.Origin, fromHex.Origin);
        Assert.Equal(fromAsm.Image, fromHex.Image);

        Assert.Throws<InvalidDataException>(() => RomImage.Load(Path.Combine(TestPaths.Root, "Applets", "Editor", "edit.asm")));
        Assert.Equal(TestPaths.Bios, RomImage.FindDefaultBios(AppContext.BaseDirectory));
    }

    [Fact]
    public void ReadsTheRepositoryBiosVersion()
    {
        Assert.Equal("1.11", BiosVersion.Of(TestPaths.Bios));
        Assert.Equal("2.13", BiosVersion.FromMessages("    const string SystemReady  = \"system ready 2.13\\n\";"));
        Assert.Null(BiosVersion.FromMessages("const string SystemReady = \"system ready\\n\";"));
    }
}
