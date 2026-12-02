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

public class InlinedDebugInfoTests
{
    [Fact]
    public void CopiedMethodsKeepASpanASymbolAndTheirLines()
    {
        // once() has one call: it is copied into Hopper() and exists only as the copy
        var result = Source.Applet("NOP\nonce();\nINY", declarations: "once()\n{\nINX\nINX\n}");
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Equal("EA E8 E8 C8 60", Source.Hex(result.Image));
        var copy = result.Methods.Single(m => m.Name == "Test.once");
        Assert.True(copy.IsInlined);
        Assert.Equal("Test.Hopper", copy.InlinedInto);
        Assert.Equal((0x0B01, 2), (copy.Address, copy.Size));
        Assert.Equal(13, copy.CallLine);           // the line of 'once();'
        Assert.Equal(5, copy.Line);                // the line of 'once()'
        Assert.Equal(0x0B01, result.Symbols["Test.once"]);
        Assert.Equal("Test.once", result.MethodAt(0x0B02)?.Name);
        Assert.Equal("Test.Hopper", result.MethodAt(0x0B03)?.Name);
        Assert.Equal(new[] { "Test.once", "Test.Hopper" }, result.MethodsAt(0x0B01).Select(m => m.Name));
        Assert.Equal(7, result.LineAt(0x0B01)?.Line); // the copied bytes map to once()'s own lines
        Assert.Equal(8, result.LineAt(0x0B02)?.Line);
        Assert.DoesNotContain("; Test.once()", result.ToListing()); // the listing shows real methods only
    }

    [Fact]
    public void SmallMethodCopiesMapToTheirOwnLines()
    {
        var result = Source.Applet("set();\nset();", declarations: "set()\n{\nLDA #1\n}");
        Assert.Equal("A9 01 A9 01 60", Source.Hex(Source.Bytes(result)));
        Assert.Equal(2, result.Methods.Count(m => m.Name == "Test.set" && m.IsInlined));
        Assert.Equal(7, result.LineAt(0x0B00)?.Line);
        Assert.Equal(7, result.LineAt(0x0B02)?.Line);
        Assert.Equal(0x0B00, result.Symbols["Test.set"]); // the first copy
    }

    [Fact]
    public void InlineMethodsHaveSpansToo()
    {
        var result = Source.Applet("NOP\nset();", declarations: "set() inline\n{\nLDA #1\nSTA 0x10\n}");
        var copy = result.Methods.Single(m => m.Name == "Test.set");
        Assert.True(copy.IsInlined);
        Assert.Equal((0x0B01, 4), (copy.Address, copy.Size));
    }

    [Fact]
    public void NestedCopiesAreNested()
    {
        var result = Source.Applet("NOP\nouter();\nINY",
            declarations: "outer()\n{\nINX\ninner();\nINX\n}\ninner()\n{\nDEX\nDEX\nDEX\nDEX\nDEX\n}");
        Assert.Equal("EA E8 CA CA CA CA CA E8 C8 60", Source.Hex(Source.Bytes(result)));
        Assert.Equal(new[] { "Test.inner", "Test.outer", "Test.Hopper" }, result.MethodsAt(0x0B03).Select(m => m.Name));
        Assert.Equal("Test.outer", result.Methods.Single(m => m.Name == "Test.inner").InlinedInto);
    }
}
