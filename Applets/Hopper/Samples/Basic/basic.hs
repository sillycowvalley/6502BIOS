program Basic
{
    // TiggerBASIC (sillycowvalley/hopper, Source/Languages/Basic), an integer BASIC, on the Hopper
    // 6502 board's serial console. Its expression parser and its errors are the original's; where
    // it compiled each line to Hopper VM code and ran that, it now runs the statements as it reads
    // them (Eval and Run). The language: variables A to Z (16-bit, wrapping), + - * / % NOT, the
    // comparisons, AND, OR; PRINT (PR), LET or v = e, v++, IF b [THEN], GOTO, GOSUB, RETURN,
    // FOR v = a TO b [STEP s] ... NEXT [v], DO ... UNTIL b, INPUT, VDU, RND = s, END, REM; the
    // functions RND, GET and TOP; ?a, !a and @(a, b) to read and write BASIC's 8 KB of memory
    // (TOP the first free byte, !160 TIME in centiseconds), and $v the string at v; it runs
    // Gordon's GIBL programs (GIBL/) as they are. Commands: NEW, LIST, RUN, CLEAR, LOAD name,
    // SAVE name, DIR, BYE; a line typed without a number runs at once. hvm basic NAME loads NAME
    // and runs it.
    #define UNCHECKED

    uses "/Source/System/System"
    uses "/Source/System/Text"
    uses "/Source/System/IO"
    uses "/Source/System/Input"
    uses "/Source/System/File"
    uses "/Source/System/Directory"
    uses "Eval"
    uses "Errors"
    uses "Source"
    uses "Expression"
    uses "Run"

    // a line number at the start: the number, and the text after it
    bool lineNumber(string line, ref uint number, ref string text)
    {
        uint i = 0;
        uint n = 0;
        while ((i < line.Length) && Char.IsDigit(line[i]))
        {
            n = n * 10 + (byte(line[i]) - 48);
            if (n > Source.LineLimit) { return false; }
            i++;
        }
        if (i == 0) { return false; }
        number = n;
        text = Text.Trim(line.Substring(i));
        return true;
    }

    listing()
    {
        <uint> lines = Source.Lines;
        foreach (var n in lines) { IO.WriteLn(n.ToString() + " " + Source.GetLine(n)); }
    }

    bool load(string name)
    {
        if (!File.Exists(name)) { IO.WriteLn("no file " + name); return false; }
        Source.Clear();
        Eval.Clear();
        file f = File.Open(name);       // a line at a time: a line read is a string with room to grow
        loop
        {
            string line = f.ReadLine();
            if (!f.IsValid()) { break; }
            uint n;
            string text;
            if (lineNumber(Text.Trim(line), ref n, ref text)) { Source.Add(n, text); }
        }
        return true;
    }

    save(string name)
    {
        file f = File.Create(name);
        if (!f.IsValid()) { IO.WriteLn("cannot save " + name); return; }
        <uint> lines = Source.Lines;
        foreach (var n in lines)
        {
            f.Append(n.ToString() + " " + Source.GetLine(n));
            f.Append(char(10));
        }
        f.Flush();
    }

    dir()
    {
        directory d = Directory.Open(System.CurrentDirectory);
        uint count = d.GetFileCount();
        for (uint i = 0; i < count; i++) { IO.WriteLn(d.GetFile(i)); }
    }

    // a command; true for BYE
    bool command(string line)
    {
        string upper = Text.ToUpper(line);
        if (upper == "NEW") { Source.Clear(); Eval.Clear(); return false; }
        if (upper == "LIST") { listing(); return false; }
        if (upper == "RUN") { Run.Program(); return false; }
        if (upper == "CLEAR") { Eval.Clear(); return false; }
        if (upper == "DIR") { dir(); return false; }
        if (upper == "BYE") { return true; }
        if (Text.StartsWith(upper, "LOAD ")) { _ = load(Text.Trim(line.Substring(5))); return false; }
        if (Text.StartsWith(upper, "SAVE ")) { save(Text.Trim(line.Substring(5))); return false; }
        Run.Immediate(line);
        return false;
    }

    Hopper()
    {
        <string> arguments = System.Arguments;
        if (arguments.Count > 0)
        {
            if (load(arguments[0])) { Run.Program(); }
            return;
        }
        IO.WriteLn("TiggerBASIC");
        loop
        {
            IO.Write('>');
            string line = Text.Trim(Input.ReadLn());
            if (line.Length == 0) { continue; }
            uint n;
            string text;
            if (lineNumber(line, ref n, ref text))
            {
                if (n == 0) { Error(2); continue; }     // bad line number
                Source.Add(n, text);
                continue;
            }
            if (command(line)) { break; }
        }
    }
}
