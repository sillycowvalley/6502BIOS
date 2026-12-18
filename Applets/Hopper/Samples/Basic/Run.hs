unit Run
{
    // TiggerBASIC's statements, run as they are read (in place of its Tokenizer, which compiled
    // each line to Hopper VM code): the program runs from a place, a line's index and the text
    // left of it; a jump (GOTO, GOSUB and RETURN, NEXT, UNTIL) sets a new place. FOR, DO and
    // GOSUB keep the place to come back to on their own stacks.
    uses "/Source/System/System"
    uses "/Source/System/Text"
    uses "/Source/System/IO"
    uses "/Source/System/Input"
    uses "Eval"
    uses "Errors"
    uses "Expression"
    uses "Source"

    <uint> lines;             // the program's line numbers, in order
    uint index;               // the line running
    string rest;              // what is left of it
    bool immediate;           // a command typed without a line number
    bool jumped;              // the last statement set a new place (its text is not the statement's rest)

    <uint> returnLines;       // GOSUB: where RETURN goes back to
    <string> returnRests;
    <uint> forLines;          // FOR: where NEXT goes back to, the variable, its limit and step
    <string> forRests;
    <uint> forVariables;
    <int> forLimits;
    <int> forSteps;
    <uint> doLines;           // DO: where UNTIL goes back to
    <string> doRests;
    uint statements;          // since the last test for Escape

    clearStacks()
    {
        returnLines.Clear(); returnRests.Clear();
        forLines.Clear(); forRests.Clear(); forVariables.Clear(); forLimits.Clear(); forSteps.Clear();
        doLines.Clear(); doRests.Clear();
    }

    // RUN: the variables cleared, from the first line
    Program()
    {
        Eval.Clear();
        clearStacks();
        lines = Source.Lines;
        immediate = false;
        index = 0;
        if (lines.Count == 0) { return; }
        load();
        execute();
    }

    // a command typed without a line number: its statements, and the program from where a
    // GOTO or GOSUB in it goes
    Immediate(string line)
    {
        lines = Source.Lines;
        Eval.LineNumber = 10000;
        immediate = true;
        rest = line;
        execute();
    }

    load()
    {
        uint number = lines[index];
        Eval.LineNumber = number;
        rest = Source.GetLine(number);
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
        immediate = false;
        index = found;
        load();
        jumped = true;
    }

    execute()
    {
        Eval.Condition = Conditions.None;
        loop
        {
            if (Eval.Condition != Conditions.None) { break; }
            TrimFront(0, ref rest);
            if (rest.Length == 0)
            {
                if (immediate) { break; }       // the command is done
                index++;
                if (index >= lines.Count) { break; }   // the program's end
                load();
                continue;
            }
            if (rest[0] == ':')
            {
                rest = rest.Substring(1);
                continue;
            }
            jumped = false;
            statement();
            if (Eval.Condition != Conditions.None) { break; }
            if (jumped) { continue; }
            TrimFront(0, ref rest);
            if ((rest.Length != 0) && (rest[0] != ':')) { Error(11); break; }   // EOL expected
            statements++;
            if ((statements & 0x3F) == 0)
            {
                if (IO.IsBreak()) { IO.WriteLn("Escape"); Eval.Condition = Conditions.Break; }
            }
        }
        if (Eval.Condition == Conditions.Exit) { Eval.Condition = Conditions.None; }
    }

    // whether rest starts with the word (either case), taken off it if so
    bool word(string w)
    {
        uint n = w.Length;
        if (rest.Length < n) { return false; }
        for (uint i = 0; i < n; i++)
        {
            if (Char.ToUpper(rest[i]) != w[i]) { return false; }
        }
        TrimFront(n, ref rest);
        return true;
    }

    // an expression of that type, its value (error 15 or 23 if it is not)
    int value(ExpressionType wanted)
    {
        ExpressionType t = ParseExpression(ref rest);
        if (Eval.Condition != Conditions.None) { return 0; }
        if (t != wanted)
        {
            Error((wanted == ExpressionType.Integer) ? 15 : 23);
            return 0;
        }
        return Eval.Pop();
    }

    statement()
    {
        if (word("RETURN")) { doReturn(); }
        else if (word("PRINT")) { print(); }
        else if (word("GOSUB")) { doGosub(); }
        else if (word("INPUT")) { input(); }
        else if (word("UNTIL")) { until(); }
        else if (word("GOTO")) { int n = value(ExpressionType.Integer); if (Eval.Condition == Conditions.None) { jumpTo(n); } }
        else if (word("NEXT")) { next(); }
        else if (word("FOR")) { doFor(); }
        else if (word("LET")) { assign(); }
        else if (word("END")) { Eval.Condition = Conditions.Exit; }
        else if (word("REM")) { rest = ""; }
        else if (word("RND"))
        {
            if (rest.StartsWith('=')) { TrimFront(1, ref rest); }
            int seed = value(ExpressionType.Integer);
            if (Eval.Condition == Conditions.None) { Eval.Seed(seed); }
        }
        else if (word("VDU"))
        {
            int c = value(ExpressionType.Integer);
            if (Eval.Condition == Conditions.None) { IO.Write(char(byte(uint(c) & 0xFF))); }
        }
        else if (word("IF")) { doIf(); }
        else if (word("DO")) { doLines.Append(index); doRests.Append(rest); }
        else if (word("PR")) { print(); }
        else if (rest.StartsWith('!') || rest.StartsWith('?') || rest.StartsWith('@')) { poke(); }
        else { assign(); }
    }

    // PRINT: strings, integers (~ in hex, $ the string at the address), ',' a space, ';' at the
    // end no new line
    print()
    {
        bool noNewLine;
        loop
        {
            TrimFront(0, ref rest);
            if ((rest.Length == 0) || (rest[0] == ':')) { break; }
            if (rest[0] == '"')
            {
                uint i = 1;
                while ((i < rest.Length) && (rest[i] != '"')) { i++; }
                if (i >= rest.Length) { Error(10); break; }    // " expected
                IO.Write(rest.Substring(1, i - 1));
                rest = rest.Substring(i + 1);
            }
            else
            {
                char form = ' ';
                if ((rest[0] == '~') || (rest[0] == '$'))
                {
                    form = rest[0];
                    TrimFront(1, ref rest);
                }
                int v = value(ExpressionType.Integer);
                if (Eval.Condition != Conditions.None) { break; }
                if (form == '~') { IO.Write(hex(uint(v))); }
                else if (form == '$') { IO.Write(Eval.StringAt(v)); }
                else { IO.Write(v.ToString()); }
            }
            TrimFront(0, ref rest);
            if (rest.StartsWith(','))
            {
                IO.Write(' ');
                TrimFront(1, ref rest);
            }
            if (rest.StartsWith(';'))
            {
                TrimFront(1, ref rest);
                noNewLine = true;
                if ((rest.Length != 0) && !rest.StartsWith(':')) { Error(11); break; }   // EOL expected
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

    // IF b [THEN] ...: when b is false, the rest of the line is not run; THEN n goes to line n
    doIf()
    {
        int b = value(ExpressionType.Boolean);
        if (Eval.Condition != Conditions.None) { return; }
        if (b == 0)
        {
            rest = "";
            return;
        }
        if (word("THEN"))
        {
            TrimFront(0, ref rest);
            if ((rest.Length > 0) && Char.IsDigit(rest[0]))
            {
                int n = value(ExpressionType.Integer);
                if (Eval.Condition == Conditions.None) { jumpTo(n); }
                return;
            }
        }
        rest = ":" + rest;      // the rest of the line runs as its statements
    }

    doGosub()
    {
        int n = value(ExpressionType.Integer);
        if (Eval.Condition != Conditions.None) { return; }
        if (returnLines.Count >= 64) { Error(7); return; }    // out of memory for the call stack
        returnLines.Append(immediate ? 0xFFFF : index);
        returnRests.Append(rest);
        jumpTo(n);
    }

    doReturn()
    {
        uint n = returnLines.Count;
        if (n == 0) { Error(8); return; }        // RETURN without GOSUB
        uint line = returnLines[n - 1];
        rest = returnRests[n - 1];
        returnLines.Remove(n - 1);
        returnRests.Remove(n - 1);
        jumped = true;
        if (line == 0xFFFF)
        {
            immediate = true;
            Eval.LineNumber = 10000;
            return;
        }
        immediate = false;
        index = line;
        Eval.LineNumber = lines[index];
    }

    // FOR v = a TO b [STEP s]
    doFor()
    {
        char v = Peek(ref rest);
        if (!Char.IsUpper(v)) { Error(25); return; }   // variable name expected
        TrimFront(1, ref rest);
        Consume('=', ref rest);
        if (Eval.Condition != Conditions.None) { return; }
        int from = value(ExpressionType.Integer);
        if (Eval.Condition != Conditions.None) { return; }
        if (!word("TO")) { Error(12); return; }   // TO expected
        int limit = value(ExpressionType.Integer);
        if (Eval.Condition != Conditions.None) { return; }
        int step = 1;
        if (word("STEP"))
        {
            step = value(ExpressionType.Integer);
            if (Eval.Condition != Conditions.None) { return; }
        }
        byte variable = byte(byte(v) - 65);
        Eval.SetVariable(variable, from);
        forLines.Append(immediate ? 0xFFFF : index);
        forRests.Append(rest);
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
        char v = Peek(ref rest);
        if (Char.IsUpper(v))
        {
            if (byte(v) - 65 != variable) { Error(14); return; }
            TrimFront(1, ref rest);
        }
        int step = forSteps[n];
        int limit = forLimits[n];
        int x = Eval.Variable(byte(variable)) + step;
        Eval.SetVariable(byte(variable), x);
        bool again = (step >= 0) ? (x <= limit) : (x >= limit);
        if (!again)
        {
            forLines.Remove(n); forRests.Remove(n); forVariables.Remove(n); forLimits.Remove(n); forSteps.Remove(n);
            return;
        }
        goBack(forLines[n], forRests[n]);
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
            doRests.Remove(n);
            return;
        }
        goBack(doLines[n], doRests[n]);
    }

    goBack(uint line, string text)
    {
        rest = text;
        jumped = true;
        if (line == 0xFFFF) { return; }          // the loop is on the typed command's line
        immediate = false;
        index = line;
        Eval.LineNumber = lines[index];
    }

    // INPUT v (a number) or INPUT $v (a string to the address v holds)
    input()
    {
        bool isString;
        if (rest.StartsWith('$'))
        {
            TrimFront(1, ref rest);
            isString = true;
        }
        char v = Peek(ref rest);
        if (!Char.IsUpper(v)) { Error(25); return; }   // variable name expected
        TrimFront(1, ref rest);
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

    // v = e, v++, $v = "text"
    assign()
    {
        bool isString;
        if (rest.StartsWith('$'))
        {
            TrimFront(1, ref rest);
            isString = true;
        }
        char v = Peek(ref rest);
        if (!Char.IsUpper(v)) { Error(3, rest[0]); return; }   // unexpected character
        TrimFront(1, ref rest);
        byte variable = byte(byte(v) - 65);
        if (!isString && Text.StartsWith(rest, "++"))
        {
            TrimFront(2, ref rest);
            Eval.SetVariable(variable, Eval.Variable(variable) + 1);
            return;
        }
        Consume('=', ref rest);
        if (Eval.Condition != Conditions.None) { return; }
        if (isString)
        {
            TrimFront(0, ref rest);
            if (!rest.StartsWith('"')) { Error(10); return; }    // " expected
            uint i = 1;
            while ((i < rest.Length) && (rest[i] != '"')) { i++; }
            if (i >= rest.Length) { Error(10); return; }
            Eval.PokeString(Eval.Variable(variable), rest.Substring(1, i - 1));
            rest = rest.Substring(i + 1);
            return;
        }
        int x = value(ExpressionType.Integer);
        if (Eval.Condition == Conditions.None) { Eval.SetVariable(variable, x); }
    }

    // ?a = v, !a = v, @(a, b) = v
    poke()
    {
        char kind = rest[0];
        TrimFront(1, ref rest);
        ExpressionType t = ParseArguments(ref rest, (kind == '@') ? 2 : 1);
        if (Eval.Condition != Conditions.None) { return; }
        if (t != ExpressionType.Integer) { Error(15); return; }
        Consume('=', ref rest);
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
