using System.Text;

namespace Hopper6502.Bios.Tests;

/// <summary>he, the Hopper editor (Applets/Editor/he.asm): driven through the console with keys and xterm mouse reports.</summary>
public class HopperEditorTests
{
    private const string Sample =
        "program P\n" +
        "{\n" +
        "    // note\n" +
        "    uses \"/Source/System/System\"\n" +
        "    Hopper()\n" +
        "    {\n" +
        "        uint n = 0x2A; /* a\n" +
        "        block */ char c = 'x';\n" +
        "    }\n" +
        "}\n";

    /// <summary>he running on a file, with the screen it drew.</summary>
    private static BiosMachine Open(string text, string name = "prog.hs")
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("he", Builds.Applet("Editor/he.asm").Image, true);
        m.Disk.Write(name, Encoding.ASCII.GetBytes(text), false);
        m.Boot();
        m.Mark();
        m.Type("he " + name + "\r");
        m.Run(120_000_000);
        return m;
    }

    private static TerminalModel Screen(BiosMachine m)
    {
        var t = new TerminalModel(80, 25);
        t.Feed(m.Output);
        return t;
    }

    /// <summary>The colour of the cell at the start (or <paramref name="offset"/> on) of the first place a text is on the screen.</summary>
    private static (byte Fore, bool Bold) ColourOf(TerminalModel t, string text, int offset = 0)
    {
        for (int r = 0; r < t.Rows; r++)
        {
            int c = t.RowText(r).IndexOf(text, StringComparison.Ordinal);
            if (c >= 0) return (t[r, c + offset].Foreground, t[r, c + offset].Bold);
        }
        throw new InvalidOperationException($"'{text}' is not on the screen");
    }

    private static string SaveAndQuit(BiosMachine m, string name = "prog.hs")
    {
        m.Type("\x0B" + "D");
        m.WaitFor("$ ", 1_000_000_000);
        m.Disk.Check();
        return Encoding.ASCII.GetString(m.Disk.Read(name));
    }

    [Fact]
    public void HopperIsDrawnInColour()
    {
        var m = Open(Sample);
        Assert.Contains("\x1B[?1002h\x1B[?1006h", m.Output);   // asks for the mouse
        var t = Screen(m);
        Assert.Equal((4, true), ColourOf(t, "program"));       // keywords: bold blue
        Assert.Equal((7, false), ColourOf(t, "P"));            // a name: plain
        Assert.Equal((2, false), ColourOf(t, "// note"));      // comments: green
        Assert.Equal((1, false), ColourOf(t, "\"/Source"));    // strings: red
        Assert.Equal((6, false), ColourOf(t, "uint"));         // types: cyan
        Assert.Equal((5, false), ColourOf(t, "0x2A"));         // numbers: magenta
        Assert.Equal((2, false), ColourOf(t, "/* a"));
        Assert.Equal((2, false), ColourOf(t, "block */"));     // a block comment over two lines
        Assert.Equal((6, false), ColourOf(t, "char"));         // after it, Hopper again
        Assert.Equal((1, false), ColourOf(t, "'x'"));
        m.Mark();
        m.Type("\x0B" + "Q");
        m.WaitFor("$ ", 1_000_000_000);
        Assert.Contains("\x1B[?1002l\x1B[?1006l", m.Output);   // gives the mouse back
    }

    [Fact]
    public void HopperAssemblyIsDrawnInItsColours()
    {
        const string asm =
            "unit U\n" +
            "{\n" +
            "    #define FAST\n" +
            "    const byte n = 0x10;   // count\n" +
            "    Go()\n" +
            "    {\n" +
            "        LDA #'a'\n" +
            "        STA ZP.TOP0\n" +
            "        if (NC) { INX }\n" +
            "        LDA table, Y\n" +
            "    }\n" +
            "}\n";
        var t = Screen(Open(asm, "u.asm"));
        Assert.Equal((4, true), ColourOf(t, "unit"));          // keywords: bold blue
        Assert.Equal((0, true), ColourOf(t, "#define"));       // directives: grey
        Assert.Equal((7, false), ColourOf(t, "FAST"));
        Assert.Equal((6, false), ColourOf(t, "byte"));         // types: cyan
        Assert.Equal((5, false), ColourOf(t, "0x10"));
        Assert.Equal((2, false), ColourOf(t, "// count"));
        Assert.Equal((7, true), ColourOf(t, "LDA"));           // mnemonics: bold white
        Assert.Equal((1, false), ColourOf(t, "'a'"));
        Assert.Equal((7, false), ColourOf(t, "ZP.TOP0"));      // a dotted name: plain
        Assert.Equal((5, true), ColourOf(t, "NC"));            // conditions: bold magenta
        Assert.Equal((7, true), ColourOf(t, "INX"));
        Assert.Equal((3, false), ColourOf(t, ", Y", 2));       // registers: yellow
    }

    [Fact]
    public void MnemonicsArePlainInHopper()
    {
        var t = Screen(Open("program P\n{\n    LDA STA\n    #ifdef X\n}\n"));
        Assert.Equal((7, false), ColourOf(t, "LDA STA"));
        Assert.Equal((0, true), ColourOf(t, "#ifdef"));
    }

    [Fact]
    public void AClickPlacesTheCursor()
    {
        var m = Open(Sample);
        m.Type("\x1B[<0;8;3M\x1B[<0;8;3m");                   // row 3, column 8: before "note"
        m.Run(20_000_000);
        m.Type("my ");
        m.Run(20_000_000);
        Assert.Contains("    // my note\n", SaveAndQuit(m));
    }

    [Fact]
    public void ADragMarksTheBlockAndCtrlXCutsIt()
    {
        var m = Open(Sample);
        m.Type("\x1B[<0;1;1M");                               // press at the start of "program P"
        m.Run(20_000_000);
        m.Type("\x1B[<32;5;1M\x1B[<32;9;1M");                 // drag to column 9
        m.Run(40_000_000);
        m.Type("\x1B[<0;9;1m");
        m.Run(20_000_000);
        var t = Screen(m);
        Assert.True(t[0, 0].Inverse);                          // the block is shown
        Assert.False(t[0, 8].Inverse);
        m.Type("\x18");                                        // Ctrl+X: cut
        m.Run(40_000_000);
        Assert.StartsWith("P\n{\n", SaveAndQuit(m));
    }

    [Fact]
    public void TheWheelScrolls()
    {
        var lines = string.Concat(Enumerable.Range(1, 60).Select(i => $"// line {i}\n"));
        var m = Open(lines, "long.hs");
        Assert.Equal("// line 1", Screen(m).RowText(0));
        m.Type("\x1B[<65;1;1M");                              // wheel down: three lines
        m.Run(60_000_000);
        Assert.Equal("// line 4", Screen(m).RowText(0));
        m.Type("\x1B[<64;1;1M");                              // and back up
        m.Run(60_000_000);
        Assert.Equal("// line 1", Screen(m).RowText(0));
        m.Type("\x0B" + "Q");
        m.WaitFor("$ ", 1_000_000_000);
    }

    [Fact]
    public void EditDoesNotAskForTheMouse()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("edit", Builds.Applet("Editor/edit.asm").Image, true);
        m.Disk.Write("prog.hs", Encoding.ASCII.GetBytes(Sample), false);
        m.Boot();
        m.Mark();
        m.Type("edit prog.hs\r");
        m.Run(120_000_000);
        Assert.DoesNotContain("\x1B[?100", m.Output);
        Assert.NotEqual((4, true), ColourOf(Screen(m), "program"));  // no colours
    }
}
