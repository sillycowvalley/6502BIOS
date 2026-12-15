using System.Text;

namespace Hopper6502;

/// <summary>One character cell of the terminal: the character and how it is drawn.</summary>
public struct TerminalCell
{
    public char Char;

    /// <summary>Foreground colour index, 0-15 (the 8 ANSI colours, then their bright forms).</summary>
    public byte Foreground;

    /// <summary>Background colour index, 0-15.</summary>
    public byte Background;

    public bool Bold;
    public bool Underline;
    public bool Inverse;

    /// <summary>The colours to draw with, after inverse is applied.</summary>
    public readonly (byte Fore, byte Back) Colours => Inverse ? (Background, Foreground) : (Foreground, Background);
}

/// <summary>Keys that a terminal sends as control characters or escape sequences.</summary>
public enum TerminalKey
{
    Enter, Backspace, Tab, Escape,
    Up, Down, Right, Left,
    Home, End, Insert, Delete, PageUp, PageDown,
    F1, F2, F3, F4, F5, F6, F7, F8, F9, F10, F11, F12,
}

/// <summary>
/// The screen of a VT100-style terminal, 80 x 25 by default, and the parser for what the
/// serial port sends it: printable characters, CR, LF (also a carriage return, as the BIOS sends
/// LF alone), backspace, tab, and the escape sequences the BIOS shell and the EDIT applet use:
/// cursor movement (ESC[H, ESC[row;colH, ESC[nA/B/C/D, ESC[nG, ESC[nd), erasing (ESC[J, ESC[K
/// with 0/1/2), inserting and deleting lines (ESC[nL, ESC[nM: the whole screen scrolls, the
/// cursor goes to column 0) and characters (ESC[n@, ESC[nP: the rest of the row shifts, the
/// cursor stays), SGR colours, bold, underline and inverse (ESC[...m; 38;5;n and 48;5;n set the
/// colour for n of 0-15, other 38/48 forms, 2;r;g;b included, are consumed with no effect),
/// save/restore cursor (ESC[s, ESC[u, ESC 7, ESC 8), show/hide cursor (ESC[?25h/l) and the
/// cursor position report (ESC[6n, answered through <see cref="Reply"/>), and xterm's mouse
/// reporting modes (ESC[?1000h clicks and the wheel, ESC[?1002h drags as well, ESC[?1006h the SGR
/// encoding; <see cref="MouseReport"/> makes the bytes the view sends). UI-free; call it from one
/// thread.
/// </summary>
public sealed class TerminalModel
{
    /// <summary>The colour index of default text (light grey) and of the background (black).</summary>
    public const byte DefaultForeground = 7, DefaultBackground = 0;

    private enum State { Normal, Escape, Csi }

    /// <summary>Which pointer events the program asked to be told about (xterm's DECSET 1000 and 1002).</summary>
    public enum MouseMode { Off, Clicks, Drags }

    /// <summary>How many lines that scroll off the top are kept.</summary>
    public const int ScrollbackLimit = 1000;

    private readonly List<TerminalCell[]> scrollback = new();

    private readonly TerminalCell[,] cells;
    private readonly StringBuilder parameters = new();
    private State state;
    private bool privateMode;
    private int savedRow, savedCol;
    private byte foreground = DefaultForeground, background = DefaultBackground;
    private bool bold, underline, inverse;

    public TerminalModel(int columns = 80, int rows = 25)
    {
        Columns = columns;
        Rows = rows;
        cells = new TerminalCell[rows, columns];
        Clear();
    }

    public int Columns { get; }
    public int Rows { get; }

    /// <summary>The cursor's row, from 0 at the top.</summary>
    public int CursorRow { get; private set; }

    /// <summary>The cursor's column, from 0 at the left.</summary>
    public int CursorCol { get; private set; }

    /// <summary>Whether the cursor is shown (ESC[?25h / ESC[?25l).</summary>
    public bool CursorVisible { get; private set; } = true;

    /// <summary>The mouse events the program wants (ESC[?1000h clicks and wheel, ESC[?1002h drags too; l: off).</summary>
    public MouseMode Mouse { get; private set; }

    /// <summary>True when mouse events are sent in the SGR encoding (ESC[?1006h), else in xterm's original one.</summary>
    public bool SgrMouse { get; private set; }

    /// <summary>Goes up by one each time the screen changes, so a view knows to repaint.</summary>
    public long Version { get; private set; }

    /// <summary>Bytes the terminal sends back on its own (the answer to ESC[6n).</summary>
    public event Action<string>? Reply;

    /// <summary>A cell of the screen.</summary>
    public TerminalCell this[int row, int col] => cells[row, col];

    /// <summary>The lines that have scrolled off the top, oldest first (at most <see cref="ScrollbackLimit"/>).</summary>
    public IReadOnlyList<TerminalCell[]> Scrollback => scrollback;

    /// <summary>A copy of one screen row's cells.</summary>
    public TerminalCell[] RowCells(int row)
    {
        var copy = new TerminalCell[Columns];
        for (int c = 0; c < Columns; c++) copy[c] = cells[row, c];
        return copy;
    }

    /// <summary>The text of a row of cells, trailing spaces removed.</summary>
    public static string TextOf(TerminalCell[] row) =>
        new string(row.Select(c => c.Char == '\0' ? ' ' : c.Char).ToArray()).TrimEnd();

    /// <summary>Clears the screen (and the scrollback) to the default colours and homes the cursor.</summary>
    public void Clear()
    {
        scrollback.Clear();
        foreground = DefaultForeground;
        background = DefaultBackground;
        bold = underline = inverse = false;
        for (int r = 0; r < Rows; r++) ClearCells(r, 0, Columns);
        CursorRow = CursorCol = 0;
        CursorVisible = true;
        Mouse = MouseMode.Off;
        SgrMouse = false;
        state = State.Normal;
        Version++;
    }

    /// <summary>Takes bytes from the serial port.</summary>
    public void Feed(IEnumerable<byte> bytes)
    {
        foreach (byte b in bytes) Feed(b);
    }

    /// <summary>Takes text (each character as one byte).</summary>
    public void Feed(string text)
    {
        foreach (char c in text) Feed((byte)c);
    }

    /// <summary>Takes one byte from the serial port.</summary>
    public void Feed(byte b)
    {
        Version++;
        switch (state)
        {
            case State.Escape:
                Escape(b);
                return;
            case State.Csi:
                Csi(b);
                return;
        }
        switch (b)
        {
            case 0x1B:
                state = State.Escape;
                return;
            case (byte)'\r':
                CursorCol = 0;
                return;
            case (byte)'\n':
                CursorCol = 0;
                LineFeed();
                return;
            case 0x08:
                if (CursorCol >= Columns) CursorCol = Columns - 1;
                if (CursorCol > 0) CursorCol--;
                return;
            case (byte)'\t':
                CursorCol = Math.Min(Columns - 1, (CursorCol / 8 + 1) * 8);
                return;
            case 0x0C: // form feed: a clear screen on many terminals
                for (int r = 0; r < Rows; r++) ClearCells(r, 0, Columns);
                CursorRow = CursorCol = 0;
                return;
        }
        if (b < 0x20 || b == 0x7F) return; // other controls (BEL, XON, XOFF) draw nothing
        Put((char)b);
    }

    private void Put(char c)
    {
        if (CursorCol >= Columns)
        {
            CursorCol = 0;
            LineFeed();
        }
        cells[CursorRow, CursorCol] = new TerminalCell
        {
            Char = c, Foreground = foreground, Background = background, Bold = bold, Underline = underline, Inverse = inverse,
        };
        CursorCol++; // may reach Columns: the wrap waits for the next character, as on a VT100
    }

    private void LineFeed()
    {
        if (CursorRow < Rows - 1)
        {
            CursorRow++;
            return;
        }
        scrollback.Add(RowCells(0));
        if (scrollback.Count > ScrollbackLimit) scrollback.RemoveAt(0);
        for (int r = 1; r < Rows; r++)
            for (int c = 0; c < Columns; c++)
                cells[r - 1, c] = cells[r, c];
        ClearCells(Rows - 1, 0, Columns);
    }

    private void Escape(byte b)
    {
        state = State.Normal;
        switch ((char)b)
        {
            case '[':
                state = State.Csi;
                parameters.Clear();
                privateMode = false;
                break;
            case '7':
                savedRow = CursorRow;
                savedCol = CursorCol;
                break;
            case '8':
                CursorRow = savedRow;
                CursorCol = savedCol;
                break;
            case 'c':
                Clear();
                break;
            case 'D':
                LineFeed();
                break;
            case 'M':
                if (CursorRow > 0) CursorRow--;
                break;
        }
    }

    private void Csi(byte b)
    {
        char c = (char)b;
        if (c == '?' && parameters.Length == 0)
        {
            privateMode = true;
            return;
        }
        if (char.IsDigit(c) || c == ';')
        {
            if (parameters.Length < 32) parameters.Append(c);
            return;
        }
        state = State.Normal;
        if (b < 0x40 || b > 0x7E) return; // not a final byte: drop the sequence
        int[] p = parameters.ToString().Split(';').Select(s => int.TryParse(s, out int v) ? v : 0).ToArray();
        int First(int fallback) => p.Length > 0 && p[0] > 0 ? p[0] : fallback;
        int Second(int fallback) => p.Length > 1 && p[1] > 0 ? p[1] : fallback;
        if (CursorCol >= Columns && c is not ('m' or 'h' or 'l' or 's' or 'n')) CursorCol = Columns - 1;
        switch (c)
        {
            case 'A': CursorRow = Math.Max(0, CursorRow - First(1)); break;
            case 'B': CursorRow = Math.Min(Rows - 1, CursorRow + First(1)); break;
            case 'C': CursorCol = Math.Min(Columns - 1, CursorCol + First(1)); break;
            case 'D': CursorCol = Math.Max(0, CursorCol - First(1)); break;
            case 'E': CursorRow = Math.Min(Rows - 1, CursorRow + First(1)); CursorCol = 0; break;
            case 'F': CursorRow = Math.Max(0, CursorRow - First(1)); CursorCol = 0; break;
            case 'G': CursorCol = Math.Clamp(First(1) - 1, 0, Columns - 1); break;
            case 'd': CursorRow = Math.Clamp(First(1) - 1, 0, Rows - 1); break;
            case 'H':
            case 'f':
                CursorRow = Math.Clamp(First(1) - 1, 0, Rows - 1);
                CursorCol = Math.Clamp(Second(1) - 1, 0, Columns - 1);
                break;
            case 'J': EraseDisplay(p.Length > 0 ? p[0] : 0); break;
            case 'K': EraseLine(p.Length > 0 ? p[0] : 0); break;
            case 'L': InsertLines(First(1)); break;
            case 'M': DeleteLines(First(1)); break;
            case '@': InsertChars(First(1)); break;
            case 'P': DeleteChars(First(1)); break;
            case 'm': Sgr(p); break;
            case 's': savedRow = CursorRow; savedCol = CursorCol; break;
            case 'u': CursorRow = savedRow; CursorCol = Math.Min(savedCol, Columns - 1); break;
            case 'h':
            case 'l':
                if (!privateMode) break;
                bool on = c == 'h';
                foreach (int mode in p)
                {
                    switch (mode)
                    {
                        case 25: CursorVisible = on; break;
                        case 1000: Mouse = on ? MouseMode.Clicks : MouseMode.Off; break;
                        case 1002: Mouse = on ? MouseMode.Drags : MouseMode.Off; break;
                        case 1006: SgrMouse = on; break;
                    }
                }
                break;
            case 'n':
                if (p.Length > 0 && p[0] == 6)
                    Reply?.Invoke($"\x1B[{CursorRow + 1};{Math.Min(CursorCol, Columns - 1) + 1}R");
                break;
        }
    }

    private void EraseDisplay(int mode)
    {
        switch (mode)
        {
            case 0:
                EraseLine(0);
                for (int r = CursorRow + 1; r < Rows; r++) ClearCells(r, 0, Columns);
                break;
            case 1:
                EraseLine(1);
                for (int r = 0; r < CursorRow; r++) ClearCells(r, 0, Columns);
                break;
            default:
                for (int r = 0; r < Rows; r++) ClearCells(r, 0, Columns);
                break;
        }
    }

    private void EraseLine(int mode)
    {
        int col = Math.Min(CursorCol, Columns - 1);
        switch (mode)
        {
            case 0: ClearCells(CursorRow, col, Columns - col); break;
            case 1: ClearCells(CursorRow, 0, col + 1); break;
            default: ClearCells(CursorRow, 0, Columns); break;
        }
    }

    /// <summary>
    /// IL: n blank rows at the cursor's row; it and the rows below move down, rows pushed past the
    /// bottom are lost. The whole screen is the scrolling region; the cursor goes to column 0.
    /// </summary>
    private void InsertLines(int n)
    {
        n = Math.Min(n, Rows - CursorRow);
        for (int r = Rows - 1; r >= CursorRow + n; r--) CopyRow(r - n, r);
        for (int r = CursorRow; r < CursorRow + n; r++) BlankCells(r, 0, Columns);
        CursorCol = 0;
    }

    /// <summary>DL: n rows deleted at the cursor's row; the rows below move up, blank rows fill the bottom. The cursor goes to column 0.</summary>
    private void DeleteLines(int n)
    {
        n = Math.Min(n, Rows - CursorRow);
        for (int r = CursorRow; r < Rows - n; r++) CopyRow(r + n, r);
        for (int r = Rows - n; r < Rows; r++) BlankCells(r, 0, Columns);
        CursorCol = 0;
    }

    /// <summary>ICH: n blanks at the cursor; the rest of the row moves right, cells pushed past the edge are lost. The cursor stays.</summary>
    private void InsertChars(int n)
    {
        n = Math.Min(n, Columns - CursorCol);
        for (int c = Columns - 1; c >= CursorCol + n; c--) cells[CursorRow, c] = cells[CursorRow, c - n];
        BlankCells(CursorRow, CursorCol, n);
    }

    /// <summary>DCH: n characters deleted at the cursor; the rest of the row moves left, blanks fill its end. The cursor stays.</summary>
    private void DeleteChars(int n)
    {
        n = Math.Min(n, Columns - CursorCol);
        for (int c = CursorCol; c < Columns - n; c++) cells[CursorRow, c] = cells[CursorRow, c + n];
        BlankCells(CursorRow, Columns - n, n);
    }

    private void CopyRow(int from, int to)
    {
        for (int c = 0; c < Columns; c++) cells[to, c] = cells[from, c];
    }

    /// <summary>Plain spaces in the default colours (what IL, DL, ICH and DCH leave behind).</summary>
    private void BlankCells(int row, int col, int count)
    {
        for (int c = col; c < col + count && c < Columns; c++)
            cells[row, c] = new TerminalCell { Char = ' ', Foreground = DefaultForeground, Background = DefaultBackground };
    }

    private void ClearCells(int row, int col, int count)
    {
        for (int c = col; c < col + count && c < Columns; c++)
            cells[row, c] = new TerminalCell { Char = ' ', Foreground = foreground, Background = background };
    }

    private void Sgr(int[] p)
    {
        if (p.Length == 0) p = new[] { 0 };
        for (int i = 0; i < p.Length; i++)
        {
            int v = p[i];
            switch (v)
            {
                case 0:
                    foreground = DefaultForeground;
                    background = DefaultBackground;
                    bold = underline = inverse = false;
                    break;
                case 1: bold = true; break;
                case 2: case 22: bold = false; break;
                case 4: underline = true; break;
                case 24: underline = false; break;
                case 7: inverse = true; break;
                case 27: inverse = false; break;
                case >= 30 and <= 37: foreground = (byte)(v - 30); break;
                case 39: foreground = DefaultForeground; break;
                case >= 40 and <= 47: background = (byte)(v - 40); break;
                case 49: background = DefaultBackground; break;
                case >= 90 and <= 97: foreground = (byte)(v - 90 + 8); break;
                case >= 100 and <= 107: background = (byte)(v - 100 + 8); break;
                case 38:
                case 48:
                    // 5;n names an xterm colour, 2;r;g;b a true one: consumed whole, so their
                    // numbers are not read as codes of their own. Only n of 0-15 has an effect.
                    if (i + 1 < p.Length && p[i + 1] == 5)
                    {
                        if (i + 2 < p.Length && p[i + 2] < 16)
                        {
                            if (v == 38) foreground = (byte)p[i + 2];
                            else background = (byte)p[i + 2];
                        }
                        i += 2;
                    }
                    else if (i + 1 < p.Length && p[i + 1] == 2)
                    {
                        i += 4;
                    }
                    break;
            }
        }
    }

    /// <summary>The text of one row, trailing spaces removed.</summary>
    public string RowText(int row)
    {
        var sb = new StringBuilder(Columns);
        for (int c = 0; c < Columns; c++) sb.Append(cells[row, c].Char);
        return sb.ToString().TrimEnd();
    }

    /// <summary>
    /// True if the cursor waits just after a prompt alone on its line: the v2 BIOS's
    /// <c>/path $ </c> or v3's <c>&gt; </c>. The shell is ready for a command (no program is running).
    /// </summary>
    public bool AtPrompt()
    {
        string row = RowText(CursorRow);
        if (CursorCol != row.Length + 1) return false;
        return row == ">" || row == " $" || (row.EndsWith(" $", StringComparison.Ordinal) && (row.StartsWith('/') || row == "? $"));
    }

    /// <summary>True if the cursor waits just after the given prompt alone on its line.</summary>
    public bool AtPrompt(string prompt) =>
        CursorCol == prompt.Length && RowText(CursorRow) == prompt.TrimEnd();

    /// <summary>The whole screen as text, one line per row, trailing blank lines removed.</summary>
    public string ScreenText()
    {
        var lines = Enumerable.Range(0, Rows).Select(RowText).ToList();
        while (lines.Count > 0 && lines[^1].Length == 0) lines.RemoveAt(lines.Count - 1);
        return string.Join("\n", lines);
    }

    /// <summary>
    /// The text between two cells (inclusive, in reading order), one line per row, for copying a
    /// selection.
    /// </summary>
    public string Text(int row1, int col1, int row2, int col2)
    {
        if (row2 < row1 || (row2 == row1 && col2 < col1)) (row1, col1, row2, col2) = (row2, col2, row1, col1);
        var lines = new List<string>();
        for (int r = row1; r <= row2; r++)
        {
            int from = r == row1 ? col1 : 0, to = r == row2 ? col2 : Columns - 1;
            var sb = new StringBuilder();
            for (int c = Math.Max(0, from); c <= Math.Min(Columns - 1, to); c++) sb.Append(cells[r, c].Char);
            lines.Add(sb.ToString().TrimEnd());
        }
        return string.Join(Environment.NewLine, lines);
    }

    /// <summary>The bytes a key sends: control characters and the VT100 / xterm sequences the EDIT applet reads.</summary>
    public static string KeySequence(TerminalKey key) => key switch
    {
        TerminalKey.Enter => "\r",
        TerminalKey.Backspace => "\b",
        TerminalKey.Tab => "\t",
        TerminalKey.Escape => "\x1B",
        TerminalKey.Up => "\x1B[A",
        TerminalKey.Down => "\x1B[B",
        TerminalKey.Right => "\x1B[C",
        TerminalKey.Left => "\x1B[D",
        TerminalKey.Home => "\x1B[H",
        TerminalKey.End => "\x1B[F",
        TerminalKey.Insert => "\x1B[2~",
        TerminalKey.Delete => "\x1B[3~",
        TerminalKey.PageUp => "\x1B[5~",
        TerminalKey.PageDown => "\x1B[6~",
        TerminalKey.F1 => "\x1B[11~",
        TerminalKey.F2 => "\x1B[12~",
        TerminalKey.F3 => "\x1B[13~",
        TerminalKey.F4 => "\x1B[14~",
        TerminalKey.F5 => "\x1B[15~",
        TerminalKey.F6 => "\x1B[17~",
        TerminalKey.F7 => "\x1B[18~",
        TerminalKey.F8 => "\x1B[19~",
        TerminalKey.F9 => "\x1B[20~",
        TerminalKey.F10 => "\x1B[21~",
        TerminalKey.F11 => "\x1B[23~",
        TerminalKey.F12 => "\x1B[24~",
        _ => "",
    };

    /// <summary>
    /// The bytes that report a mouse event to the program, or null when it did not ask for this one
    /// (<see cref="Mouse"/>). <paramref name="button"/> is 0 left, 1 middle, 2 right, 64 wheel up,
    /// 65 wheel down; <paramref name="row"/> and <paramref name="col"/> count from 0;
    /// <paramref name="motion"/> is a move with the button held (sent only in
    /// <see cref="MouseMode.Drags"/>). SGR: ESC[&lt;b;x;yM, ending m on a release; else ESC[M and three
    /// bytes, each the value plus 32 (a release is button 3; a place past 223 cannot be told).
    /// </summary>
    public string? MouseReport(int button, int row, int col, bool release = false, bool motion = false)
    {
        if (Mouse == MouseMode.Off || (motion && Mouse != MouseMode.Drags)) return null;
        if (button >= 64 && release) return null;
        int code = button + (motion ? 32 : 0);
        if (SgrMouse) return $"\x1B[<{code};{col + 1};{row + 1}{(release ? 'm' : 'M')}";
        if (col > 222 || row > 222) return null;
        if (release) code = 3;
        return $"\x1B[M{(char)(code + 32)}{(char)(col + 1 + 32)}{(char)(row + 1 + 32)}";
    }

    /// <summary>
    /// The byte Ctrl and a punctuation key send, as on a VT100: Ctrl+/ or Ctrl+? (and Ctrl+_)
    /// 0x1F, Ctrl+[ 0x1B, Ctrl+\ 0x1C, Ctrl+] 0x1D, Ctrl+^ (Ctrl+6) 0x1E, Ctrl+@ (Ctrl+2, Ctrl+Space)
    /// 0x00; null for other keys. The key is given as its unshifted character.
    /// </summary>
    public static byte? ControlPunctuation(char key) => key switch
    {
        '/' or '?' or '-' or '_' => 0x1F,
        '[' => 0x1B,
        '\\' => 0x1C,
        ']' => 0x1D,
        '6' or '^' => 0x1E,
        '2' or '@' or ' ' => 0x00,
        _ => null,
    };

    /// <summary>The byte Ctrl and a letter send (Ctrl+C is 0x03), or null for anything but a letter.</summary>
    public static byte? ControlByte(char letter) =>
        char.IsAsciiLetter(letter) ? (byte)(char.ToUpperInvariant(letter) - '@') : null;

    /// <summary>
    /// Pasted text as the bytes to send: line ends become CR (Enter), tabs stay, other controls and
    /// characters outside ASCII are dropped.
    /// </summary>
    public static byte[] PasteBytes(string text)
    {
        var bytes = new List<byte>(text.Length);
        string normal = text.Replace("\r\n", "\r").Replace('\n', '\r');
        foreach (char c in normal)
        {
            if (c == '\r' || c == '\t' || (c >= 0x20 && c < 0x7F)) bytes.Add((byte)c);
        }
        return bytes.ToArray();
    }
}
