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

    /// <summary>The IDE's console's answer to DA: the Reggie terminal (Docs/IDE.md).</summary>
    private const string ReggieAnswer = "\x1B[?1;2;82;7c";

    /// <summary>he running on a file, with the screen it drew; <paramref name="answer"/> is the terminal's answer to DA (none: a plain VT100 that does not answer).</summary>
    private static BiosMachine Open(string text, string name = "prog.hs", string answer = "")
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("he", Builds.Applet("Editor/he.asm").Image, true);
        m.Disk.Write(name, Encoding.ASCII.GetBytes(text), false);
        m.Boot();
        m.Mark();
        m.Type("he " + name + "\r" + answer);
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

    /// <summary>The colour the Reggie terminal draws the first place a text is on the screen with (0xRGB).</summary>
    private static int RgbOf(TerminalModel t, string text)
    {
        for (int r = 0; r < t.Rows; r++)
        {
            int c = t.RowText(r).IndexOf(text, StringComparison.Ordinal);
            if (c >= 0) return (t[r, c].ForeRgb & TerminalCell.RgbSet) != 0 ? t[r, c].ForeRgb & 0xFFF : -1;
        }
        throw new InvalidOperationException($"'{text}' is not on the screen");
    }

    /// <summary>A Reggie terminal key, CSI = n k (Hopper's value: Ctrl+K is 0xE042 | Control 0x0200).</summary>
    private static string Key(int value) => $"\x1B[={value}k";

    /// <summary>A Reggie terminal pointer report, CSI = n;x;y;u;d;s p.</summary>
    private static string Pointer(int key, int x, int y, int up = 0, int s = 128) => $"\x1B[={key};{x};{y};{up};0;{s}p";

    [Fact]
    public void OnTheReggieTerminalTheColoursAreTheIdes()
    {
        var m = Open(Sample, answer: ReggieAnswer);
        Assert.Contains("\x1B[?82h\x1B[?85h", m.Output);      // its extensions and moves
        Assert.DoesNotContain("\x1B[?1002h", m.Output);
        var t = Screen(m);
        Assert.Equal(0x59D, RgbOf(t, "program"));             // keywords #569CD6
        Assert.Equal(0x695, RgbOf(t, "// note"));             // comments #6A9955
        Assert.Equal(0xC97, RgbOf(t, "\"/Source"));           // strings #CE9178
        Assert.Equal(0x4CB, RgbOf(t, "uint"));                // types #4EC9B0
        Assert.Equal(0xBCA, RgbOf(t, "0x2A"));                // numbers #B5CEA8
        Assert.Equal(0xDDD, RgbOf(t, "Hopper()"));            // text #D4D4D4
        m.Mark();
        m.Type(Key(0xE042 | 0x200) + "Q");                    // Ctrl+K Q
        m.WaitFor("$ ", 1_000_000_000);
        Assert.Contains("\x1B[?85l\x1B[?82l", m.Output);      // gives the terminal back
    }

    [Fact]
    public void OnTheReggieTerminalAClickPlacesTheCursor()
    {
        var m = Open(Sample, answer: ReggieAnswer);
        m.Type(Pointer(0xE0FF, 7, 2) + Pointer(0xE0FF, 7, 2, up: 1));   // before "note"
        m.Run(20_000_000);
        m.Type("my ");
        m.Run(20_000_000);
        m.Type(Key(0xE042 | 0x200) + "D");                     // Ctrl+K D
        m.WaitFor("$ ", 1_000_000_000);
        Assert.Contains("    // my note\n", Encoding.ASCII.GetString(m.Disk.Read("prog.hs")));
    }

    [Fact]
    public void OnTheReggieTerminalADragMarksTheBlockAndTheWheelScrolls()
    {
        var m = Open(Sample, answer: ReggieAnswer);
        m.Type(Pointer(0xE0FC, 3, 3));                         // a move with no button: nothing
        m.Type(Pointer(0xE0FF, 0, 0));
        m.Run(20_000_000);
        m.Type(Pointer(0xE0FC, 4, 0) + Pointer(0xE0FC, 8, 0));
        m.Run(40_000_000);
        m.Type(Pointer(0xE0FF, 8, 0, up: 1));
        m.Run(20_000_000);
        m.Type(Key(0xE022 | 0x200));                          // Ctrl+X: cut
        m.Run(40_000_000);
        m.Type(Key(0xE042 | 0x200) + "D");
        m.WaitFor("$ ", 1_000_000_000);
        Assert.StartsWith("P\n{\n", Encoding.ASCII.GetString(m.Disk.Read("prog.hs")));

        var lines = string.Concat(Enumerable.Range(1, 60).Select(i => $"// line {i}\n"));
        m = Open(lines, "long.hs", ReggieAnswer);
        m.Type(Pointer(0xE0FE, 0, 0, s: 127));                 // the wheel, one notch towards you
        m.Run(60_000_000);
        Assert.Equal("// line 4", Screen(m).RowText(0));
        m.Type(Pointer(0xE0FE, 0, 0, s: 129));
        m.Run(60_000_000);
        Assert.Equal("// line 1", Screen(m).RowText(0));
    }
}
