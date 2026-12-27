using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>The keyboard on the keyboard and mouse card (Applets/Screen/Keys.asm): its keys are the console's input.</summary>
public class KeyboardCardTests
{
    private static (BiosMachine Machine, InputCard Keyboard, VideoCard Screen) Machine(long clockHz = HopperSbcV2.FastClockHz, Action<CfDisk>? prepare = null)
    {
        var m = new BiosMachine(boot: false, clockHz: clockHz, slots: new CardSlots()).WithCommands();
        var card = new VideoCard(m.Sbc);
        var keyboard = new InputCard(m.Sbc);
        m.Sbc.Slots!.Cards.Add(card);
        m.Sbc.Slots!.Cards.Add(keyboard);
        m.Disk.Write("bin/screen", Builds.Applet("Screen/screen.asm").Image, true);
        prepare?.Invoke(m.Disk);
        m.Boot();
        return (m, keyboard, card);
    }

    /// <summary>What the console's input ring got since the last call.</summary>
    private static string Ring(BiosMachine m, ref int from)
    {
        var text = new System.Text.StringBuilder();
        for (; from != m.Sbc.PeekRam(0x06); from = from + 1 & 0xFF) text.Append((char)m.Sbc.PeekRam((ushort)(0x0500 + from)));
        return text.ToString();
    }

    /// <summary>Runs until the module has sent all it has, and half a repeat's wait more.</summary>
    private static void Settle(BiosMachine m, InputCard keyboard)
    {
        while (keyboard.Pending > 0) m.Sbc.RunCycles(m.Sbc.ClockHz / 100);
        m.Sbc.RunCycles(m.Sbc.ClockHz / 50);
    }

    [Theory]
    [InlineData(HopperSbcV2.FastClockHz)]
    [InlineData(HopperSbcV2.BringUpClockHz)]
    public void KeysTypeAtTheShell(long clockHz)
    {
        var (m, keyboard, card) = Machine(clockHz);
        m.Mark();
        keyboard.Type("echo Hello-1.2\r");
        string text = m.WaitFor("/ $ ", 100_000_000);
        m.Sbc.RunCycles(clockHz / 50);
        Assert.Equal("echo Hello-1.2\nHello-1.2\n/ $ ", text.Replace("\r", ""));
        Assert.Equal(new[] { "/ $ echo Hello-1.2", "Hello-1.2", "/ $" }, Enumerable.Range(0, 3).Select(card.RowText));
        Assert.Equal(0, card.Crowded);
        Assert.Equal(0, keyboard.Uart.OverrunCount);
        Assert.Contains("hi\n", m.Command("echo hi"));                      // the serial port types too
    }

    /// <summary>
    /// edit and turbo typed at from the card's keyboard: after each step the video card shows what a
    /// serial terminal does, row for row, with the cursor in the same place.
    /// </summary>
    [Fact]
    public void TheEditorsDrawTheSameOnTheScreenAsOnATerminal()
    {
        var (m, keyboard, card) = Machine(prepare: d =>
        {
            Builds.Install(d, "edit", "Editor/edit.asm");
            Builds.Install(d, "turbo", "Turbo/turbo.asm");
            d.Write("f.c", System.Text.Encoding.ASCII.GetBytes(string.Concat(Enumerable.Range(1, 40).Select(i => $"int line{i};\n"))), false);
        });
        var terminal = new TerminalModel();
        terminal.Feed("/ $ ");                                              // the screen starts at the prompt
        m.Sbc.Transmitted += b => terminal.Feed(b);
        void Step(string name, Action keys)
        {
            keys();
            Settle(m, keyboard);
            m.Sbc.RunCycles(m.Sbc.ClockHz * 2);
            Assert.Equal(Enumerable.Range(0, 30).Select(r => terminal.RowText(r).TrimEnd()), Enumerable.Range(0, 30).Select(card.RowText));
            Assert.True((terminal.CursorRow, terminal.CursorCol) == (card.Cursor.Row, card.Cursor.Column), name + ": the cursor");
        }
        const byte home = 0x4A, pageUp = 0x4B, delete = 0x4C, end = 0x4D, pageDown = 0x4E, down = 0x51, up = 0x52;
        Step("edit", () => keyboard.Type("edit f.c\r"));
        Assert.Contains("File loaded.", card.RowText(29) + card.RowText(28));
        Step("down past the bottom", () => { for (int i = 0; i < 34; i++) keyboard.Press(down); });
        Step("type", () => keyboard.Type("char c; "));
        Step("new lines", () => keyboard.Type("\r\r"));
        Step("page up", () => keyboard.Press(pageUp));
        Step("home, backspace", () => { keyboard.Press(home); keyboard.Type("ab\b\b\b"); });
        Step("delete", () => keyboard.Press(delete));
        Step("end, page down", () => { keyboard.Press(end); keyboard.Press(pageDown); });
        m.Sbc.Reset();
        m.Sbc.RunCycles(m.Sbc.ClockHz * 2);
        terminal = new TerminalModel();
        terminal.Feed(string.Join("\r\n", Enumerable.Range(0, card.Cursor.Row + 1).Select(card.RowText)) + " ");
        Step("turbo", () => keyboard.Type("turbo\r"));
        foreach (string keys in new[] { "y", "w", "t.pas\r", "e", "program t;\rbegin writeln('hi') end.\r" })
            Step("turbo: " + keys, () => keyboard.Type(keys));
        Step("turbo: up", () => keyboard.Press(up));
        Assert.Equal("program t;", card.RowText(0));
        Assert.Equal(0, card.Crowded);
        Assert.Equal(0, keyboard.Uart.OverrunCount);
    }

    /// <summary>Under a program that never reads its input, so what the keys send stays in the ring.</summary>
    [Fact]
    public void EveryKeySendsATerminalsBytes()
    {
        var (m, keyboard, _) = Machine(prepare: d => d.Write("bin/spin", Spin(), true));
        m.Type("spin\r");
        m.WaitFor("*", 100_000_000);
        int at = m.Sbc.PeekRam(0x06);
        string Of(Action keys)
        {
            keys();
            Settle(m, keyboard);
            return Ring(m, ref at);
        }
        const string all = "1234567890-=[]\\;'`,./!@#$%^&*()_+{}|:\"~<>? \r\x1B\b\tabcxyzABCXYZ";
        Assert.Equal(all[..40], Of(() => keyboard.Type(all[..40])));
        Assert.Equal(all[40..], Of(() => keyboard.Type(all[40..])));
        string[] sequences =
        {
            "11~", "12~", "13~", "14~", "15~", "17~", "18~", "19~", "20~", "21~", "23~", "24~", "", "", "",
            "2~", "H", "5~", "3~", "F", "6~", "C", "D", "B", "A",
        };
        for (int i = 0; i < sequences.Length; i++)
            Assert.Equal(sequences[i] == "" ? "" : "\x1B[" + sequences[i], Of(() => keyboard.Press(0x3A + i)));
        Assert.Equal("\x01\x1A\x1F\x7F", Of(() =>
        {
            foreach (int usage in new[] { 0x04, 0x1D, 0x38, 0x2A }) keyboard.Press(usage, InputCard.LeftControl);
        }));

        // the keypad: movement, then with Num Lock digits
        Assert.Equal("/*-+\r", Of(() => { for (int u = 0x54; u <= 0x58; u++) keyboard.Press(u); }));
        Assert.Equal("\x1B[F\x1B[B\x1B[6~\x1B[D\x1B[C", Of(() => { for (int u = 0x59; u <= 0x5E; u++) keyboard.Press(u); }));
        Assert.Equal("\x1B[H\x1B[A\x1B[5~\x1B[2~\x1B[3~", Of(() => { for (int u = 0x5F; u <= 0x63; u++) keyboard.Press(u); }));
        Assert.Equal("1234567890.", Of(() => { keyboard.Press(0x53); for (int u = 0x59; u <= 0x63; u++) keyboard.Press(u); }));
        Assert.Equal("\x1B[F", Of(() => { keyboard.Press(0x53); keyboard.Press(0x59); }));

        // Caps Lock shifts the letters only, and Shift undoes it
        Assert.Equal("A1b", Of(() => { keyboard.Press(0x39); keyboard.Press(0x04); keyboard.Press(0x1E); keyboard.Press(0x05, InputCard.LeftShift); }));
        Assert.Equal("a", Of(() => { keyboard.Press(0x39); keyboard.Press(0x04); }));
        Assert.Equal("", Of(() => keyboard.Press(0x65)));                    // the menu key: none
    }

    [Fact]
    public void AHeldKeyRepeatsUntilItIsLetGo()
    {
        var (m, keyboard, _) = Machine(prepare: d => d.Write("bin/spin", Spin(), true));
        m.Type("spin\r");
        m.WaitFor("*", 100_000_000);
        int at = m.Sbc.PeekRam(0x06);
        keyboard.Press(0x04, holdMilliseconds: 400);
        Settle(m, keyboard);
        Assert.Equal("a", Ring(m, ref at));
        keyboard.Press(0x52, holdMilliseconds: 800);                        // 500 ms, then one every 30
        Settle(m, keyboard);
        int ups = Ring(m, ref at).Split('\x1B').Length - 1;
        Assert.InRange(ups, 11, 12);
        keyboard.KeyDown(0x04);                                             // rolled: the last down repeats
        keyboard.KeyDown(0x05);
        keyboard.KeyUp(0x04);
        keyboard.Hold(560);
        keyboard.KeyUp(0x05);
        Settle(m, keyboard);
        Assert.Matches("^abb{2,3}$", Ring(m, ref at));
        m.Sbc.RunCycles(m.Sbc.ClockHz);
        Assert.Equal("", Ring(m, ref at));
    }

    [Fact]
    public void BrokenFramesMakeNoKeys()
    {
        var (m, keyboard, _) = Machine(prepare: d => d.Write("bin/spin", Spin(), true));
        m.Type("spin\r");
        m.WaitFor("*", 100_000_000);
        int at = m.Sbc.PeekRam(0x06);
        keyboard.Send(0x12, 0x57, 0x57, 0xAB, 0x80, 0xFF);                  // junk, and the module's status
        keyboard.MouseMove(300, -20);
        keyboard.MouseButton(0, true);
        keyboard.Type("a");
        keyboard.Send(0x57, 0xAB, 0x01, 0x00, 0x00, 0x04);                  // cut short: the next frame is whole
        keyboard.Type("b");
        keyboard.Send(0x57, 0xAB);
        keyboard.Type("c");
        keyboard.Send(0x57, 0xAB, 0x01, 0, 0, 1, 1, 1, 1, 1, 1);            // too many keys
        keyboard.Type("d");
        keyboard.Send(0x57, 0xAB, 0x01, 0, 0, 0, 0x08, 0, 0, 0, 0);         // a slot left empty before a key
        Settle(m, keyboard);
        Assert.Equal("abcde", Ring(m, ref at));
    }

    [Fact]
    public void ControlCStopsAProgram()
    {
        var (m, keyboard, _) = Machine(prepare: d => d.Write("bin/spin", Spin(), true));
        m.Type("spin\r");
        m.WaitFor("*", 100_000_000);
        m.Mark();
        keyboard.Press(0x06, InputCard.LeftControl);
        m.WaitFor("/ $ ", 100_000_000);
    }

    /// <summary>With a key held through a long listing on the screen: nothing lost, no access too close, and the same screen.</summary>
    [Fact]
    public void KeysWhileTheScreenDraws()
    {
        string lines = string.Concat(Enumerable.Range(1, 200).Select(i => $"line {i} \x1B[3{i % 8}mof colour\x1B[m\n"));
        var (m, keyboard, card) = Machine(prepare: d => d.Write("t", System.Text.Encoding.ASCII.GetBytes(lines), false));
        m.Mark();
        m.Type("cat t\r");
        for (int i = 0; i < 25; i++) keyboard.Type("x");
        m.WaitFor("line 200", 200_000_000);
        while (keyboard.Pending > 0) m.Sbc.RunCycles(m.Sbc.ClockHz / 100);
        m.Sbc.RunCycles(m.Sbc.ClockHz / 10);
        Assert.Equal(0, card.Crowded);
        Assert.Equal(0, keyboard.Uart.OverrunCount);
        Assert.Equal("/ $ " + new string('x', 25), card.RowText(29));
        Assert.Equal(Enumerable.Range(172, 29).Select(i => $"line {i} of colour"), Enumerable.Range(0, 29).Select(card.RowText));
    }

    [Fact]
    public void ScreenOffLeavesTheKeyboardAlone()
    {
        var (m, keyboard, _) = Machine();
        m.Command("screen off");
        int at = m.Sbc.PeekRam(0x06);
        keyboard.Type("abcdefghij");
        Settle(m, keyboard);
        Assert.Equal("", Ring(m, ref at));
        Assert.False(keyboard.Irq);
        m.Command("screen");
        Settle(m, keyboard);
        at = m.Sbc.PeekRam(0x06);
        keyboard.Type("k");
        Settle(m, keyboard);
        Assert.Equal("k", Ring(m, ref at));
    }

    /// <summary>A program that prints * and then loops until a break.</summary>
    private static byte[] Spin()
    {
        string path = Path.Combine(TestPaths.Repo("Applets/Commands"), "spin.asm");
        const string text = """
            program Spin
            {
                #define CPU_65C02
                uses "../System/Definitions"
                uses "../System/Print"
                uses "../System/Serial"
                Hopper()
                {
                    LDA #'*'
                    Print.Char();
                    loop
                    {
                        Serial.IsBreak();
                        if (C) { break; }
                    }
                }
            }
            """;
        var built = Hopper6502.Asm.Assembler.Assemble(path, new Hopper6502.Asm.AssemblerOptions { ReadFile = p => p == path ? text : File.Exists(p) ? File.ReadAllText(p) : null });
        Assert.True(built.Success, string.Join("\n", built.Messages));
        return built.Image;
    }
}
