unit Eval
{
    // What TiggerBASIC's code generator (HopperCode, its Platform and Memory) did, done at once:
    // the expression parser (Expression) calls these as it reads an expression, and they work on
    // a stack of values here instead of writing Hopper VM code to run later. The variables A to
    // Z; BASIC's memory, MemorySize bytes that ?, ! and @ and the $ strings reach (TOP its first
    // free byte, 0); the condition that stops a line (an error, Escape, END); the text helpers.
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "Errors"

    flags Conditions
    {
        None   = 0x00,
        Error  = 0x01,     // an error was reported
        Break  = 0x02,     // Escape stopped the program
        Exit   = 0x04,     // END, or the program's last line
    }

    enum Op
    {
        Add, Sub, Mul, Div, Mod, Lt, Le, Gt, Ge, Eq, Ne, And, Or, Not,
    }

    const uint MemorySize = 2048;

    Conditions condition;
    uint lineNumber;            // the line running (10000 for a command typed without one)
    int[26] variables;
    int[32] stack;
    uint sp;
    byte[MemorySize] memory;

    Conditions Condition { get { return condition; } set { condition = value; } }
    uint LineNumber { get { return lineNumber; } set { lineNumber = value; } }

    // NEW and CLEAR: the variables 0, the stack empty
    Clear()
    {
        for (uint i = 0; i < 26; i++) { variables[i] = 0; }
        sp = 0;
    }

    Push(int value)
    {
        if (sp >= 32) { Error(6); return; }     // out of memory for the expression stack
        stack[sp] = value;
        sp++;
    }

    int Pop()
    {
        if (sp == 0) { Error(21); return 0; }   // internal system error
        sp--;
        return stack[sp];
    }

    PushInt(int value) { Push(value); }
    GetVariable(byte index) { Push(variables[index]); }
    int Variable(byte index) { return variables[index]; }
    SetVariable(byte index, int value) { variables[index] = value; }
    Negate() { Push(-Pop()); }
    PushTOP() { Push(0); }
    Rnd() { Push(int(UInt.Random())); }
    Seed(int seed) { UInt.Seed(uint(seed)); }

    // GET: the next key typed, waiting for it
    Get() { Push(int(byte(IO.Read()))); }

    Operation(Op op)
    {
        int right = Pop();
        int left = (op == Op.Not) ? 0 : Pop();
        int result;
        switch (op)
        {
            case Op.Add: { result = left + right; }
            case Op.Sub: { result = left - right; }
            case Op.Mul: { result = left * right; }
            case Op.Div:
            {
                if (right == 0) { Error(16); result = 0; }   // division by zero
                else { result = left / right; }
            }
            case Op.Mod:
            {
                if (right == 0) { Error(16); result = 0; }
                else { result = left % right; }
            }
            case Op.Lt: { result = (left < right) ? 1 : 0; }
            case Op.Le: { result = (left <= right) ? 1 : 0; }
            case Op.Gt: { result = (left > right) ? 1 : 0; }
            case Op.Ge: { result = (left >= right) ? 1 : 0; }
            case Op.Eq: { result = (left == right) ? 1 : 0; }
            case Op.Ne: { result = (left != right) ? 1 : 0; }
            case Op.And: { result = ((left != 0) && (right != 0)) ? 1 : 0; }
            case Op.Or: { result = ((left != 0) || (right != 0)) ? 1 : 0; }
            case Op.Not: { result = ~right; }
        }
        Push(result);
    }

    // ?a: the byte at a; !a: the word at a; @(a, b): bit b of the byte at a
    bool inMemory(int address, uint size)
    {
        if ((address < 0) || (uint(address) + size > MemorySize)) { Error(22); return false; }   // past BASIC's memory
        return true;
    }

    PeekB()
    {
        int address = Pop();
        if (!inMemory(address, 1)) { Push(0); return; }
        Push(int(memory[uint(address)]));
    }

    PeekW()
    {
        int address = Pop();
        if (!inMemory(address, 2)) { Push(0); return; }
        uint a = uint(address);
        Push(int(uint(memory[a]) + (uint(memory[a + 1]) << 8)));
    }

    PeekBit()
    {
        int bit = Pop();
        int address = Pop();
        if (!inMemory(address, 1)) { Push(0); return; }
        Push(int((uint(memory[uint(address)]) >> (uint(bit) & 7)) & 1));
    }

    PokeB(int address, int value)
    {
        if (!inMemory(address, 1)) { return; }
        memory[uint(address)] = byte(uint(value) & 0xFF);
    }

    PokeW(int address, int value)
    {
        if (!inMemory(address, 2)) { return; }
        uint a = uint(address);
        uint v = uint(value);
        memory[a] = byte(v & 0xFF);
        memory[a + 1] = byte(v >> 8);
    }

    PokeBit(int address, int bit, int value)
    {
        if (!inMemory(address, 1)) { return; }
        uint a = uint(address);
        uint mask = 1 << (uint(bit) & 7);
        uint b = memory[a];
        if (value != 0) { b = b | mask; } else { b = b & ~mask; }
        memory[a] = byte(b);
    }

    // A $ string: its characters from address to a 0 (BASIC's memory holds them)
    string StringAt(int address)
    {
        string s;
        if ((address < 0) || (uint(address) >= MemorySize)) { Error(22); return s; }
        uint a = uint(address);
        while ((a < MemorySize) && (memory[a] != 0))
        {
            s = s + char(memory[a]);
            a++;
        }
        return s;
    }

    PokeString(int address, string s)
    {
        if (!inMemory(address, s.Length + 1)) { return; }
        uint a = uint(address);
        for (uint i = 0; i < s.Length; i++) { memory[a + i] = byte(s[i]); }
        memory[a + s.Length] = 0;
    }

    // ---- reading a line's text (TiggerBASIC's own helpers) ----

    // the next character past spaces, in upper case (0 at the end)
    char Peek(ref string content)
    {
        while (content.StartsWith(' ')) { content = content.Substring(1); }
        return (content.Length > 0) ? Char.ToUpper(content[0]) : char(0);
    }

    char PeekNth(ref string content, uint nth)
    {
        while (content.StartsWith(' ')) { content = content.Substring(1); }
        return (content.Length > nth) ? Char.ToUpper(content[nth]) : char(0);
    }

    // the token, in either case, else error 3 (or 9 at the end)
    Consume(char token, ref string content)
    {
        while (content.StartsWith(' ')) { content = content.Substring(1); }
        if ((content.Length > 0) && (Char.ToUpper(content[0]) == token))
        {
            content = content.Substring(1);
            return;
        }
        if (content.Length != 0) { Error(3, content[0]); } else { Error(9); }
    }

    TrimFront(uint count, ref string content)
    {
        content = content.Substring(count);
        while (content.StartsWith(' ')) { content = content.Substring(1); }
    }
}
