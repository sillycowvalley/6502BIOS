unit Ast
{
    // The board compiler's syntax trees (src/Hopper6502.Hopper/Compiler/Syntax.cs, record for
    // record): hc2 reads a method's body into nodes and works out what each means (the binding, the
    // type, the constant it folds to); hc3 makes the code from them. The trees are in an area at a
    // fixed address (Area, AreaSize) in both programs, so a node's address is the same in each: hc2
    // writes a method's area into name.hst, and hc3 puts it back there. Each node starts with its
    // kind (1 byte), its line (2 bytes) and the next node in its list (2 bytes: a block's
    // statements, a call's arguments, a switch's cases and labels); its fields follow at the
    // offsets below. A field that holds no node is 0.

    friend HC2, HC3, Compile, Output, Expr, Decls2, Emit, Parse, Types, Ast, Spell, Bind, HstOut, Gen, Stmt, HstIn;

    const byte astSlots = 0xC0;             // 0xC0-0xC7
    const uint free     = astSlots+0;       // where the next node goes
    const byte freeL    = astSlots+0;
    const byte freeH    = astSlots+1;
    const byte limitL   = astSlots+2;
    const byte limitH   = astSlots+3;
    const byte startL   = astSlots+4;       // the area
    const byte startH   = astSlots+5;
    const uint Node     = astSlots+6;       // the node just made (New), and a node being looked at
    const byte NodeL    = astSlots+6;
    const byte NodeH    = astSlots+7;

    // the header
    const byte Kind  = 0;
    const byte Line  = 1;                   // 2 bytes
    const byte Next  = 3;                   // 2 bytes
    const byte A     = 5;                   // the fields: A, B, C, D (2 bytes each), E (1 byte)
    const byte B     = 7;
    const byte C     = 9;
    const byte D     = 11;
    const byte E     = 13;
    // what hc2 works out
    const byte Bind  = 14;                  // what a name means (Bind...)
    const byte Ref   = 15;                  // 2 bytes: its variable or declaration
    const byte Type  = 17;                  // its type (Types), or a local's declared type
    const byte Fold  = 18;                  // the type of the constant it folds to (Types.None: none)
    const byte Value = 19;                  // 4 bytes: the constant (a string's: its text's address in the area)
    const byte Literal = 23;                // the constant is a literal (HopperCompiler.Folded.IsLiteral)
    const byte Size  = 24;                  // a node's size (each the same: simple)

    // the trees' area, the same in hc2 and hc3 (inside each one's memory block)
    const uint Area     = 0xC000;
    const uint AreaSize = 0x1800;           // 6 KB: 256 nodes

    // the statements                          fields
    const byte SBlock    = 1;               // A first statement
    const byte SLocal    = 2;               // A name, B type, C init
    const byte SAssign   = 3;               // A target, B value, E the operator (a Tokens symbol)
    const byte SIncDec   = 4;               // A target, E 1 for ++
    const byte SCall     = 5;               // A the call
    const byte SDiscard  = 6;               // A value
    const byte SIf       = 7;               // A condition, B then (a block), C else (a statement)
    const byte SWhile    = 8;               // A condition, B body
    const byte SLoop     = 9;               // B body
    const byte SFor      = 10;              // A condition, B body, C init, D step
    const byte SForeach  = 11;              // A name, B body, C collection
    const byte SSwitch   = 12;              // A value, B first case, C default (a block)
    const byte SCase     = 13;              // A first label, B body: a switch's case
    const byte SLabel    = 14;              // A low, B high: a case's label
    const byte SBreak    = 15;
    const byte SContinue = 16;
    const byte SReturn   = 17;              // A value
    // hc2's own, for what the IDE's compiler emits through hidden locals (Through, Foreach)
    const byte SSeq      = 18;              // A first statement: statements in order (no scope)
    const byte SRelease  = 19;              // Ref the hidden local's number: RELL it
    // the expressions
    const byte XInt      = 32;              // A, B the value (4 bytes, low first)
    const byte XFloat    = 33;              // A, B the bits
    const byte XChar     = 34;              // A the value
    const byte XString   = 35;              // A the string (its length, then its characters, in the tokens)
    const byte XBool     = 36;              // A the value (0 or 1)
    const byte XName     = 37;              // A name
    const byte XMember   = 38;              // A target, B name
    const byte XCall     = 39;              // A callee, B first argument, C, D, E (1): the call resolved (hc2)
    const byte XArg      = 40;              // A value, E 1 for ref: a call's argument
    const byte XCast     = 41;              // A value, E the type (a Tokens keyword)
    const byte XIndex    = 42;              // A target, B index
    const byte XUnary    = 43;              // A operand, E the operator
    const byte XBinary   = 44;              // A left, B right, E the operator
    const byte XCond     = 45;              // A condition, B when true, C when false
    const byte XCount    = 46;              // A a string, array or list: its Length or Count (hc2's)
    // a type's syntax                         A name (or a Tokens keyword in E with A 0), B the unit's
    const byte TType     = 48;              // name for Unit.Name, C size, D list element; bit 0 of
                                            // the line's high byte... (see Parse.Type): E keyword
    // E's bit 7 on an expression: it was in parentheses (Parser.parenthesised)
    const byte Parenthesised = 0x80;

    // The area at Area: nothing in it.
    Init()
    {
        LDA #(Area % 256)
        STA startL
        STA freeL
        LDA #(Area / 256)
        STA startH
        STA freeH
        LDA #((Area + AreaSize) % 256)
        STA limitL
        LDA #((Area + AreaSize) / 256)
        STA limitH
    }

    // IDX = A (low), Y (high) bytes in the area (a string's copy); C clear if there is no room
    Bytes()
    {
        PHA
        LDA freeL
        STA ZP.IDXL
        LDA freeH
        STA ZP.IDXH
        PLA
        CLC
        ADC freeL
        STA freeL
        TYA
        ADC freeH
        STA freeH
        CMP limitH
        if (Z)
        {
            LDA freeL
            CMP limitL
        }
        if (C)
        {
            if (NZ) { CLC return; }
        }
        SEC
    }

    // Empties the area (the next method's nodes from its start).
    Clear()
    {
        LDA startL
        STA freeL
        LDA startH
        STA freeH
    }

    // A new node of kind A on line ZP.TOP0/1 (the fields all 0): Node. C clear if there is no room.
    New()
    {
        PHA
        // the next free place: Node for now
        CLC
        LDA freeL
        ADC #Size
        STA NodeL
        LDA freeH
        ADC #0
        STA NodeH
        CMP limitH
        if (Z)
        {
            LDA NodeL
            CMP limitL
        }
        if (C)
        {
            if (NZ) { PLA CLC return; }
        }
        // swap: Node = free, free = the next free place
        LDA freeL
        LDX NodeL
        STA NodeL
        STX freeL
        LDA freeH
        LDX NodeH
        STA NodeH
        STX freeH
        LDY #(Size - 1)
        LDA #0
        loop
        {
            STA [Node], Y
            DEY
            if (Z) { break; }
        }
        PLA
        STA [Node]
        LDY #Fold
        LDA #0xFF                   // Types.None: no constant
        STA [Node], Y
        LDY #Line
        LDA ZP.TOP0
        STA [Node], Y
        INY
        LDA ZP.TOP1
        STA [Node], Y
        SEC
    }
}
