unit Run
{
    // TiggerBASIC's statements, run as they are read (in place of its Tokenizer, which compiled
    // each line to Hopper VM code): the program runs from a place, a line's index and a position
    // in its text (Eval's cursor); a jump (GOTO, GOSUB and RETURN, NEXT, UNTIL) sets a new place.
    // FOR, DO and GOSUB keep the place to come back to on their own stacks.
    uses "/Source/System/System"
    uses "/Source/System/Text"
    uses "/Source/System/IO"
    uses "/Source/System/Input"
    uses "Eval"
    uses "Errors"
    uses "Expression"
    uses "Source"

    const uint Typed = 0xFFFF;  // the line index of the command typed without a line number

    <uint> lines;             // the program's line numbers, in order
    uint index;               // the line running (Typed for the typed command)
    string command;           // the typed command
    bool jumped;              // the last statement set a new place (not the statement's end)

    <uint> returnLines;       // GOSUB: where RETURN goes back to
    <uint> returnAts;
    <uint> forLines;          // FOR: where NEXT goes back to, the variable, its limit and step
    <uint> forAts;
    <uint> forVariables;
    <int> forLimits;
    <int> forSteps;
    <uint> doLines;           // DO: where UNTIL goes back to
    <uint> doAts;
    uint statements;          // since the last test for Escape

    clearStacks()
    {
        returnLines.Clear(); returnAts.Clear();
        forLines.Clear(); forAts.Clear(); forVariables.Clear(); forLimits.Clear(); forSteps.Clear();
        doLines.Clear(); doAts.Clear();
    }

    // RUN: the variables cleared, from the first line
    Program()
    {
        Eval.Clear();
        clearStacks();
        lines = Source.Lines;
        if (lines.Count == 0) { return; }
        index = Typed - 1;
        place(0, 0);
        execute();
    }

    // a command typed without a line number: its statements, and the program from where a
    // GOTO or GOSUB in it goes
    Immediate(string line)
    {
        lines = Source.Lines;
        command = line;
        index = Typed - 1;
        place(Typed, 0);
        execute();
    }

    // the place to run from: a line (its index, or Typed) and a position in it
    place(uint line, uint at)
    {
        if (line == Typed)
        {
            Eval.LineNumber = 10000;
            if (index != Typed) { Eval.Read(command); }
        }
        else
        {
            uint number = lines[line];
            Eval.LineNumber = number;
            if (index != line) { Eval.Read(Source.GetLine(number)); }
        }
        index = line;
        Eval.At = at;
    }

    // the index of line number n, or error 2
    bool find(int n, ref uint found)
    {
        uint low = 0;
        uint high = lines.Count;
        while (low < high)
        {
            uint middle = (low + high) / 2;
            uint at = lines[middle];
            if (int(at) == n) { found = middle; return true; }
            if (int(at) < n) { low = middle + 1; } else { high = middle; }
        }
        Error(2);       // bad line number
        return false;
    }

    jumpTo(int n)
    {
        uint found;
        if (!find(n, ref found)) { return; }
        place(found, 0);
        jumped = true;
    }

    execute()
    {
        Eval.Condition = Conditions.None;
        loop
        {
            if (Eval.Condition != Conditions.None) { break; }
            char c = Peek();
            if (c == char(0))
            {
                if (index == Typed) { break; }          // the command is done
                if (index + 1 >= lines.Count) { break; } // the program's end
                place(index + 1, 0);
                continue;
            }
            if (c == ':')
            {
                Eval.At = Eval.At + 1;
                continue;
            }
            jumped = false;
            statement();
            if (Eval.Condition != Conditions.None) { break; }
            if (!jumped)
            {
                c = Peek();
                if ((c != char(0)) && (c != ':')) { Error(11); break; }   // EOL expected
            }
            statements++;
            if ((statements & 0x3F) == 0)
            {
                if (IO.IsBreak()) { IO.WriteLn("Escape"); Eval.Condition = Conditions.Break; }
            }
        }
        if (Eval.Condition == Conditions.Exit) { Eval.Condition = Conditions.None; }
    }

    // an expression of that type, its value (error 15 or 23 if it is not)
    int value(ExpressionType wanted)
    {
        ExpressionType t = ParseExpression();
        if (Eval.Condition != Conditions.None) { return 0; }
        if (t != wanted)
        {
            Error((wanted == ExpressionType.Integer) ? 15 : 23);
            return 0;
        }
        return Eval.Pop();
    }

    // the text from the cursor to the next ", the cursor past it (error 10 if there is none)
    bool quoted(ref string s)
    {
        string text = Eval.Text;
        uint start = Eval.At + 1;
        uint i = start;
        while ((i < text.Length) && (text[i] != '"')) { i++; }
        if (i >= text.Length) { Error(10); return false; }    // " expected
        s = text.Substring(start, i - start);
        Eval.At = i + 1;
        return true;
    }

    statement()
    {
        char c = Peek();
        if (Word("RETURN")) { doReturn(); }
        else if (Word("PRINT")) { print(); }
        else if (Word("GOSUB")) { doGosub(); }
        else if (Word("INPUT")) { input(); }
        else if (Word("UNTIL")) { until(); }
        else if (Word("GOTO")) { int n = value(ExpressionType.Integer); if (Eval.Condition == Conditions.None) { jumpTo(n); } }
        else if (Word("NEXT")) { next(); }
        else if (Word("FOR")) { doFor(); }
        else if (Word("LET")) { assign(); }
        else if (Word("END")) { Eval.Condition = Conditions.Exit; }
        else if (Word("REM")) { Eval.At = Eval.Text.Length; }
        else if (Word("RND"))
        {
            if (Peek() == '=') { Skip(1); }
            int seed = value(ExpressionType.Integer);
            if (Eval.Condition == Conditions.None) { Eval.Seed(seed); }
        }
        else if (Word("VDU"))
        {
            loop
            {
                int v = value(ExpressionType.Integer);
                if (Eval.Condition != Conditions.None) { break; }
                IO.Write(char(byte(uint(v) & 0xFF)));
                if (Peek() != ',') { break; }
                Skip(1);
            }
        }
        else if (Word("IF")) { doIf(); }
        else if (Word("DO")) { doLines.Append(index); doAts.Append(Eval.At); }
        else if (Word("PR")) { print(); }
        else if ((c == '!') || (c == '?') || (c == '@')) { poke(); }
        else { assign(); }
    }

    // PRINT: strings, integers (~ in hex, $ the string at the address), ',' a space, ';' at the
    // end no new line
    print()
    {
        bool noNewLine;
        loop
        {
            char c = Peek();
            if ((c == char(0)) || (c == ':')) { break; }
            if (c == '"')
            {
                string s;
                if (!quoted(ref s)) { break; }
                IO.Write(s);
            }
            else
            {
                char form = ' ';
                if ((c == '~') || (c == '$'))
                {
                    form = c;
                    Skip(1);
                }
                int v = value(ExpressionType.Integer);
                if (Eval.Condition != Conditions.None) { break; }
                if (form == '~') { IO.Write(hex(uint(v))); }
                else if (form == '$') { IO.Write(Eval.StringAt(v)); }
                else { IO.Write(v.ToString()); }
            }
            c = Peek();
            if (c == ',')
            {
                IO.Write(' ');
                Skip(1);
                c = Peek();
            }
            if (c == ';')
            {
                Skip(1);
                noNewLine = true;
                c = Peek();
                if ((c != char(0)) && (c != ':')) { Error(11); break; }   // EOL expected
            }
        }
        if ((Eval.Condition == Conditions.None) && !noNewLine) { IO.WriteLn(); }
    }

    string hex(uint v)
    {
        string s;
        for (uint shift = 16; shift > 0; shift = shift - 4)
        {
            uint d = (v >> (shift - 4)) & 0x0F;
            s = s + ((d < 10) ? char(48 + d) : char(55 + d));
        }
        return s;
    }

    // IF b [THEN] ...: when b is false, the rest of the line is not run; THEN n goes to line n;
    // otherwise the rest of the line runs as its statements
    doIf()
    {
        int b = value(ExpressionType.Boolean);
        if (Eval.Condition != Conditions.None) { return; }
        if (b == 0)
        {
            Eval.At = Eval.Text.Length;
            return;
        }
        if (Word("THEN"))
        {
            if (Char.IsDigit(Peek()))
            {
                int n = value(ExpressionType.Integer);
                if (Eval.Condition == Conditions.None) { jumpTo(n); }
                return;
            }
        }
        jumped = true;          // no end of statement here: the next one follows
    }

    doGosub()
    {
        int n = value(ExpressionType.Integer);
        if (Eval.Condition != Conditions.None) { return; }
        if (returnLines.Count >= 64) { Error(7); return; }    // out of memory for the call stack
        returnLines.Append(index);
        returnAts.Append(Eval.At);
        jumpTo(n);
    }

    doReturn()
    {
        uint n = returnLines.Count;
        if (n == 0) { Error(8); return; }        // RETURN without GOSUB
        n--;
        uint line = returnLines[n];
        uint at = returnAts[n];
        returnLines.Remove(n);
        returnAts.Remove(n);
        place(line, at);
        jumped = true;
    }

    // FOR v = a TO b [STEP s]
    doFor()
    {
        char v = Peek();
        if (!Char.IsUpper(v)) { Error(25); return; }   // variable name expected
        Skip(1);
        Consume('=');
        if (Eval.Condition != Conditions.None) { return; }
        int from = value(ExpressionType.Integer);
        if (Eval.Condition != Conditions.None) { return; }
        if (!Word("TO")) { Error(12); return; }   // TO expected
        int limit = value(ExpressionType.Integer);
        if (Eval.Condition != Conditions.None) { return; }
        int step = 1;
        if (Word("STEP"))
        {
            step = value(ExpressionType.Integer);
            if (Eval.Condition != Conditions.None) { return; }
        }
        byte variable = byte(byte(v) - 65);
        Eval.SetVariable(variable, from);
        forLines.Append(index);
        forAts.Append(Eval.At);
        forVariables.Append(variable);
        forLimits.Append(limit);
        forSteps.Append(step);
    }

    // NEXT [v]: the variable stepped; back to after its FOR until it passes the limit
    next()
    {
        uint n = forLines.Count;
        if (n == 0) { Error(14); return; }       // NEXT without FOR
        n--;
        uint variable = forVariables[n];
        char v = Peek();
        if (Char.IsUpper(v))
        {
            if (byte(v) - 65 != variable) { Error(14); return; }
            Skip(1);
        }
        int step = forSteps[n];
        int limit = forLimits[n];
        int x = Eval.Variable(byte(variable)) + step;
        Eval.SetVariable(byte(variable), x);
        bool again = (step >= 0) ? (x <= limit) : (x >= limit);
        if (!again)
        {
            forLines.Remove(n); forAts.Remove(n); forVariables.Remove(n); forLimits.Remove(n); forSteps.Remove(n);
            return;
        }
        place(forLines[n], forAts[n]);
        jumped = true;
    }

    // UNTIL b: back to after its DO while b is false
    until()
    {
        uint n = doLines.Count;
        if (n == 0) { Error(20); return; }       // UNTIL without DO
        n--;
        int b = value(ExpressionType.Boolean);
        if (Eval.Condition != Conditions.None) { return; }
        if (b != 0)
        {
            doLines.Remove(n);
            doAts.Remove(n);
            return;
        }
        place(doLines[n], doAts[n]);
        jumped = true;
    }

    // INPUT v (a number) or INPUT $v (a string to the address v holds)
    input()
    {
        bool isString;
        if (Peek() == '$')
        {
            Skip(1);
            isString = true;
        }
        char v = Peek();
        if (!Char.IsUpper(v)) { Error(25); return; }   // variable name expected
        Skip(1);
        byte variable = byte(byte(v) - 65);
        loop
        {
            IO.Write('?');
            string typed = Input.ReadLn();
            if (isString)
            {
                Eval.PokeString(Eval.Variable(variable), typed);
                break;
            }
            int number;
            if (Input.TryParseInt(Text.Trim(typed), ref number))
            {
                Eval.SetVariable(variable, number);
                break;
            }
        }
    }

    // v = e, v++, $v = "text", $v = $w
    assign()
    {
        bool isString;
        if (Peek() == '$')
        {
            Skip(1);
            isString = true;
        }
        char v = Peek();
        if (!Char.IsUpper(v)) { Error(3, Eval.Here); return; }   // unexpected character
        Skip(1);
        byte variable = byte(byte(v) - 65);
        if (!isString && (Peek() == '+') && (PeekNth(1) == '+'))
        {
            Skip(2);
            Eval.SetVariable(variable, Eval.Variable(variable) + 1);
            return;
        }
        Consume('=');
        if (Eval.Condition != Conditions.None) { return; }
        if (isString)
        {
            char c = Peek();
            if (c == '$')
            {
                // $b = $a: the string copied
                Skip(1);
                int from = value(ExpressionType.Integer);
                if (Eval.Condition == Conditions.None) { Eval.PokeString(Eval.Variable(variable), Eval.StringAt(from)); }
                return;
            }
            if (c != '"') { Error(10); return; }    // " expected
            string s;
            if (quoted(ref s)) { Eval.PokeString(Eval.Variable(variable), s); }
            return;
        }
        int x = value(ExpressionType.Integer);
        if (Eval.Condition == Conditions.None) { Eval.SetVariable(variable, x); }
    }

    // ?a = v, !a = v, @(a, b) = v
    poke()
    {
        char kind = Peek();
        Skip(1);
        ExpressionType t = ParseArguments((kind == '@') ? 2 : 1);
        if (Eval.Condition != Conditions.None) { return; }
        if (t != ExpressionType.Integer) { Error(15); return; }
        Consume('=');
        if (Eval.Condition != Conditions.None) { return; }
        int x = value(ExpressionType.Integer);
        if (Eval.Condition != Conditions.None) { return; }
        if (kind == '@')
        {
            int bit = Eval.Pop();
            int address = Eval.Pop();
            Eval.PokeBit(address, bit, x);
        }
        else
        {
            int address = Eval.Pop();
            if (kind == '!') { Eval.PokeW(address, x); } else { Eval.PokeB(address, x); }
        }
    }
}
