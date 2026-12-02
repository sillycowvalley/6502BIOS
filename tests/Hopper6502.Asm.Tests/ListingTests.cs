namespace Hopper6502.Asm.Tests;

public class ListingTests
{
    [Fact]
    public void ListingShowsMethodsCodeDataAndSymbols()
    {
        var result = Source.Applet("LDA #(s % 256)\nwork();\nwork();", declarations: "const string s = \"AB\";\nwork() { INX INX INX INX }");
        Assert.True(result.Success, string.Join("\n", result.Messages));
        string[] lines = result.ToListing().Split('\n');
        Assert.Equal("; Hopper 6502 listing of Main.asm", lines[0]);
        Assert.Equal("; CPU_65C02S, applet, 0x0B00-0x0B0F, 16 bytes", lines[1]);
        Assert.Contains("; Test.Hopper()   Main.asm(7)   8 bytes", lines);
        Assert.Contains("0B00  A9 0D                        9  LDA #(s % 256)", lines);
        Assert.Contains("0B02  20 08 0B                    10  work();", lines);
        Assert.Contains("0B05  4C 08 0B                    11  work();", lines);
        Assert.Contains("; Test.work()   Main.asm(6)   5 bytes", lines);
        Assert.Contains("0B0D  41 42 00                 Test.s", lines);
        Assert.Contains("0B08  Test.work", lines);
        Assert.Contains("0B0D  Test.s", lines);
        Assert.DoesNotContain(lines, l => l.EndsWith(' '));
    }

    [Fact]
    public void RomListingShowsTheVectors()
    {
        var result = Source.Assemble("program P\n{\n#define CPU_65C02S\n#define ROM_8K\nHopper() { NOP }\n}");
        string listing = result.ToListing();
        Assert.Contains("FFFC  00 E0                    RESET", listing);
        Assert.Contains("ROM, 0xE000", listing.Split('\n')[1]);
    }

    [Fact]
    public void LongTablesWrap()
    {
        var result = Source.Applet("LDA t", declarations: "const byte[] t = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 };");
        string[] lines = result.ToListing().Split('\n');
        Assert.Contains("0B04  01 02 03 04 05 06 07 08  Test.t", lines);
        Assert.Contains("0B0C  09 0A", lines);
    }
}
