unit Decls
{
    // hc's reading of each file's top level (src/Hopper6502.Hopper/Compiler/Parser.cs, ParseFile and
    // TopLevel): the file's name and kind, and each declaration with where its parts are in the
    // file's tokens, for hc2. Types, expressions and bodies are not read here, only stepped over
    // (hc2 reads them where these offsets say).
    //
    // A file's declarations, one after another (an offset is 2 bytes, from the file's first token;
    // "none" is 0xFFFF):
    //   1 const     name, place, type, value
    //   2 enum      name, place, count (1 byte), each member: name, place, value or none
    //   3 flags     as enum
    //   4 record    name, place, count, each member: type, name, place
    //   5 delegate  name, place, result or none, count, each parameter: ref (1 byte), type, name, place
    //   6 global    name, place, type, init or none
    //   7 method    name, place, flags (1 byte: 1 system, 2 the entry, 4 a property, 8 its set),
    //               result or none, count, each parameter as delegate's, body ('{') or none
    // A property's set follows its get as a method of its own: the property's name and place, no
    // result, one parameter (not ref, the property's type, "value" at the 'set').
    // A name is its number in the names (2 bytes); a place is its token's offset.

    friend HC;

    const byte KConst    = 1;
    const byte KEnum     = 2;
    const byte KFlags    = 3;
    const byte KRecord   = 4;
    const byte KDelegate = 5;
    const byte KGlobal   = 6;
    const byte KMethod   = 7;

    const byte FSystem   = 1;
    const byte FEntry    = 2;
    const byte FProperty = 4;
    const byte FSetter   = 8;

    const byte declSlots = 0xA0;            // 0xA0-0xAF
    const uint cur       = declSlots+0;     // the token being read
    const byte curL      = declSlots+0;
    const byte curH      = declSlots+1;
    const byte startL    = declSlots+2;     // the file's first token
    const byte startH    = declSlots+3;
    const uint out       = declSlots+4;     // where the next byte of the tables goes
    const byte outL      = declSlots+4;
    const byte outH      = declSlots+5;
    const byte limitL    = declSlots+6;
    const byte limitH    = declSlots+7;
    const byte isProgram = declSlots+8;
    const uint count     = declSlots+9;     // where a count goes, to be filled in
    const byte countL    = declSlots+9;
    const byte countH    = declSlots+10;
    const byte n         = declSlots+11;    // the count
    const byte depth     = declSlots+12;
    const uint saved     = declSlots+13;
    const byte savedL    = declSlots+13;
    const byte savedH    = declSlots+14;
    const byte UnitNameL = declSlots+15;    // the file's unit (or program) name
    // more
    const byte UnitNameH = 0xB0;
    const byte DeclsL    = 0xB1;            // how many declarations the file has
    const byte DeclsH    = 0xB2;
    const byte ErrorL    = 0xB3;            // why Read failed (the line from Line())
    const byte ErrorH    = 0xB4;
    const byte savedSP   = 0xB5;
    const byte typeL     = 0xB6;            // a method's result type
    const byte typeH     = 0xB7;
    const byte which     = 0xB8;            // what follows a type and a name
    const byte targetL   = 0xB9;            // Line's token
    const byte targetH   = 0xBA;

    const string errStart    = "a file starts with 'program' or 'unit'";
    const string errName     = "a name expected";
    const string errBrace    = "'{' expected";
    const string errEnd      = "'}' expected at the end of the file";
    const string errAfter    = "nothing may follow the file's closing '}'";
    const string errUses     = "uses takes a string";
    const string errSemi     = "';' expected";
    const string errAssign   = "'=' expected";
    const string errType     = "a type expected";
    const string errClose    = "'>' expected";
    const string errBracket  = "']' expected";
    const string errParen    = "'(' expected";
    const string errParenEnd = "')' expected";
    const string errGet      = "a property's 'get' expected";
    const string value       = "value";
    const string errDict     = "dictionaries are not supported yet";
    const string errBody     = "'}' expected";
    const string errRoom     = "out of memory for the declarations";

    // The file whose tokens start at A (low), Y (high): its top level into the tables at out
    // (before limit). C set; C clear with Error set and cur at the token it stopped at.
    Read()
    {
        STA startL
        STA curL
        STY startH
        STY curH
        TSX
        STX savedSP
        STZ DeclsL
        STZ DeclsH
        STZ isProgram
        kind();
        CMP #(Tokens.TKeyword + Tokens.KProgram)
        if (Z) { INC isProgram }
        else
        {
            CMP #(Tokens.TKeyword + Tokens.KUnit)
            if (NZ) { LDA #(errStart % 256) LDY #(errStart / 256) fail(); }
        }
        skip();
        expectName();
        LDA ZP.ACCL
        STA UnitNameL
        LDA ZP.ACCH
        STA UnitNameH
        LDA #(Tokens.TSymbol + Tokens.SLBrace)
        LDX #(errBrace % 256)
        LDY #(errBrace / 256)
        expect();
        loop
        {
            kind();
            CMP #(Tokens.TSymbol + Tokens.SRBrace)
            if (Z) { break; }
            CMP #Tokens.TEnd
            if (Z) { LDA #(errEnd % 256) LDY #(errEnd / 256) fail(); }
            CMP #(Tokens.TKeyword + Tokens.KUses)
            if (Z)
            {
                skip();
                kind();
                CMP #Tokens.TString
                if (NZ) { LDA #(errUses % 256) LDY #(errUses / 256) fail(); }
                skip();
                continue;
            }
            CMP #(Tokens.TKeyword + Tokens.KFriend)
            if (Z)
            {
                skip();
                expectName();
                semicolon();
                continue;
            }
            topLevel();
            INC DeclsL
            if (Z) { INC DeclsH }
        }
        skip();
        kind();
        if (NZ) { LDA #(errAfter % 256) LDY #(errAfter / 256) fail(); }
        SEC
    }

    // stop with the message at A, Y: back to Read's caller, C clear
    fail()
    {
        STA ErrorL
        STY ErrorH
        LDX savedSP
        TXS
        CLC
    }

    // ---- the tokens ----

    // A = the token at cur (line marks stepped over); Z set at the end of the file
    kind()
    {
        loop
        {
            LDA [cur]
            CMP #Tokens.TLine
            if (NZ) { ORA #0 return; }
            CLC
            LDA curL
            ADC #2
            STA curL
            if (C) { INC curH }
        }
    }

    // cur past the token there
    skip()
    {
        kind();
        LDX #1
        CMP #Tokens.TName
        if (Z) { LDX #3 }
        CMP #Tokens.TInteger
        if (Z) { LDX #5 }
        CMP #Tokens.TFloat
        if (Z) { LDX #5 }
        CMP #Tokens.TChar
        if (Z) { LDX #2 }
        CMP #Tokens.TString
        if (Z)
        {
            LDY #1
            LDA [cur], Y
            CLC
            ADC #2
            TAX
            if (C) { INC curH }
        }
        TXA
        CLC
        ADC curL
        STA curL
        if (C) { INC curH }
    }

    // A = the token after the one at cur (cur kept)
    after()
    {
        LDA curL
        PHA
        LDA curH
        PHA
        skip();
        kind();
        STA n
        PLA
        STA curH
        PLA
        STA curL
        LDA n
    }

    // C set (and the token taken) if the token at cur is A
    accept()
    {
        STA n
        kind();
        CMP n
        if (NZ) { CLC return; }
        skip();
        SEC
    }

    // the token at cur must be A (else the message at X, Y): taken
    expect()
    {
        STX ErrorL
        STY ErrorH
        STA n
        kind();
        CMP n
        if (NZ)
        {
            LDA ErrorL
            LDY ErrorH
            fail();
        }
        skip();
    }

    semicolon()
    {
        LDA #(Tokens.TSymbol + Tokens.SSemicolon)
        LDX #(errSemi % 256)
        LDY #(errSemi / 256)
        expect();
    }

    // a name: ACC = its number, taken
    expectName()
    {
        kind();
        CMP #Tokens.TName
        if (NZ) { LDA #(errName % 256) LDY #(errName / 256) fail(); }
        LDY #1
        LDA [cur], Y
        STA ZP.ACCL
        INY
        LDA [cur], Y
        STA ZP.ACCH
        skip();
    }

    // ---- the tables ----

    // A onto the tables
    emit()
    {
        PHA
        LDA outH
        CMP limitH
        if (Z)
        {
            LDA outL
            CMP limitL
        }
        if (C) { PLA LDA #(errRoom % 256) LDY #(errRoom / 256) fail(); }
        PLA
        STA [out]
        INC outL
        if (Z) { INC outH }
    }

    // the offset of the token at cur
    emitPlace()
    {
        kind();
        LDA curL
        STA savedL
        LDA curH
        STA savedH
        emitSaved();
    }

    // the offset of the token at saved (both bytes made before either is written: emit changes C)
    emitSaved()
    {
        SEC
        LDA savedL
        SBC startL
        PHA
        LDA savedH
        SBC startH
        TAY
        PLA
        PHY
        emit();
        PLA
        emit();
    }

    emitNone()
    {
        LDA #0xFF
        emit();
        LDA #0xFF
        emit();
    }

    // the name at cur, then its place: taken
    emitName()
    {
        kind();
        LDA curL
        STA savedL
        LDA curH
        STA savedH
        expectName();
        LDA ZP.ACCL
        emit();
        LDA ZP.ACCH
        emit();
        // its place: where it was
        emitSaved();
    }

    // a count to come: its byte kept at count
    startCount()
    {
        LDA outL
        STA countL
        LDA outH
        STA countH
        LDA #0
        emit();
    }

    incCount()
    {
        LDA [count]
        INC A
        STA [count]
    }

    // ---- the top level ----

    topLevel()
    {
        kind();
        CMP #(Tokens.TKeyword + Tokens.KConst)
        if (Z) { constDecl(); return; }
        CMP #(Tokens.TKeyword + Tokens.KEnum)
        if (Z) { LDA #KEnum enumDecl(); return; }
        CMP #(Tokens.TKeyword + Tokens.KFlags)
        if (Z) { LDA #KFlags enumDecl(); return; }
        CMP #(Tokens.TKeyword + Tokens.KRecord)
        if (Z) { recordDecl(); return; }
        CMP #(Tokens.TKeyword + Tokens.KDelegate)
        if (Z) { delegateDecl(); return; }
        CMP #(Tokens.TSymbol + Tokens.SLBrace)
        if (Z)
        {
            LDA isProgram
            if (NZ) { entryBlock(); return; }
            LDA #(Tokens.TSymbol + Tokens.SLBrace)
        }
        CMP #Tokens.TName
        if (Z)
        {
            after();
            CMP #(Tokens.TSymbol + Tokens.SLParen)
            if (Z) { voidMethod(); return; }
        }
        typedDecl();
    }

    // const Type name = value ;
    constDecl()
    {
        skip();
        LDA #KConst
        emit();
        // the type first in the source, the name first in the table
        kind();
        LDA curL
        PHA
        LDA curH
        PHA
        skipType();
        emitName();
        PLA
        STA savedH
        PLA
        STA savedL
        emitSaved();
        LDA #(Tokens.TSymbol + Tokens.SAssign)
        LDX #(errAssign % 256)
        LDY #(errAssign / 256)
        expect();
        emitPlace();
        skipExpression();
        semicolon();
    }

    // enum|flags name { member [= value], ... }   (A = KEnum or KFlags)
    enumDecl()
    {
        emit();
        skip();
        emitName();
        LDA #(Tokens.TSymbol + Tokens.SLBrace)
        LDX #(errBrace % 256)
        LDY #(errBrace / 256)
        expect();
        startCount();
        loop
        {
            kind();
            CMP #(Tokens.TSymbol + Tokens.SRBrace)
            if (Z) { break; }
            incCount();
            emitName();
            LDA #(Tokens.TSymbol + Tokens.SAssign)
            accept();
            if (C)
            {
                emitPlace();
                skipExpression();
            }
            else
            {
                emitNone();
            }
            LDA #(Tokens.TSymbol + Tokens.SComma)
            accept();
            if (NC) { break; }
        }
        LDA #(Tokens.TSymbol + Tokens.SRBrace)
        LDX #(errBody % 256)
        LDY #(errBody / 256)
        expect();
    }

    // record name { Type member; ... }
    recordDecl()
    {
        LDA #KRecord
        emit();
        skip();
        emitName();
        LDA #(Tokens.TSymbol + Tokens.SLBrace)
        LDX #(errBrace % 256)
        LDY #(errBrace / 256)
        expect();
        startCount();
        loop
        {
            kind();
            CMP #(Tokens.TSymbol + Tokens.SRBrace)
            if (Z) { break; }
            incCount();
            emitPlace();
            skipType();
            emitName();
            semicolon();
        }
        skip();
    }

    // delegate [Type] name ( params ) ;
    delegateDecl()
    {
        LDA #KDelegate
        emit();
        skip();
        // no result when a name is followed by '('
        kind();
        CMP #Tokens.TName
        if (Z)
        {
            after();
            CMP #(Tokens.TSymbol + Tokens.SLParen)
            if (Z)
            {
                emitName();
                emitNone();
                params();
                semicolon();
                return;
            }
        }
        typeThenName();
        params();
        semicolon();
    }

    // Type name: the name and place, then the type's offset, in the table
    typeThenName()
    {
        kind();
        LDA curL
        PHA
        LDA curH
        PHA
        skipType();
        emitName();
        PLA
        STA savedH
        PLA
        STA savedL
        emitSaved();
    }

    // ( [ref] Type name, ... ): the count, then each
    params()
    {
        LDA #(Tokens.TSymbol + Tokens.SLParen)
        LDX #(errParen % 256)
        LDY #(errParen / 256)
        expect();
        startCount();
        kind();
        CMP #(Tokens.TSymbol + Tokens.SRParen)
        if (NZ)
        {
            loop
            {
                incCount();
                LDA #(Tokens.TKeyword + Tokens.KRef)
                accept();
                LDA #0
                ROL A
                emit();
                emitPlace();
                skipType();
                emitName();
                LDA #(Tokens.TSymbol + Tokens.SComma)
                accept();
                if (NC) { break; }
            }
        }
        LDA #(Tokens.TSymbol + Tokens.SRParen)
        LDX #(errParenEnd % 256)
        LDY #(errParenEnd / 256)
        expect();
    }

    // a program's { ... } at its top level: Hopper()
    entryBlock()
    {
        LDA #KMethod
        emit();
        LDA #0xFF                   // no name: "Hopper"
        emit();
        emit();
        emitPlace();
        LDA #FEntry
        emit();
        emitNone();                 // no result
        LDA #0                      // no parameters
        emit();
        emitPlace();
        skipBlock();
    }

    // name ( params ) body: a method with no result (the entry if a program's Hopper)
    voidMethod()
    {
        LDA #KMethod
        emit();
        // the entry: a program's Hopper
        LDA #0
        STA n
        LDY #1
        LDA [cur], Y
        STA savedL
        INY
        LDA [cur], Y
        STA savedH
        LDA isProgram
        if (NZ)
        {
            isHopper();
            if (C) { LDA #FEntry STA n }
        }
        LDA n
        PHA
        emitName();
        PLA
        emit();                     // the flags so far
        LDA outL
        PHA
        LDA outH
        PHA                         // (the flags' byte is just before out)
        emitNone();
        params();
        PLA
        STA savedH
        PLA
        STA savedL
        body();
    }

    // C set if the name numbered savedL/H is "Hopper"
    isHopper()
    {
        LDA savedL
        STA ZP.ACCL
        LDA savedH
        STA ZP.ACCH
        Names.Spell();
        LDY #0
        loop
        {
            LDA hopper, Y
            if (Z)
            {
                CPY Names.Length
                if (Z) { SEC return; }
                CLC
                return;
            }
            CPY Names.Length
            if (Z) { CLC return; }
            CMP Names.Buffer, Y
            if (NZ) { CLC return; }
            INY
        }
    }

    const string hopper = "Hopper";

    // system; | library; | { ... }: the body's offset (none for system), and the system flag in
    // the flags byte, which is at savedL/H - 1
    body()
    {
        kind();
        CMP #(Tokens.TKeyword + Tokens.KSystem)
        if (Z) { systemBody(); return; }
        CMP #(Tokens.TKeyword + Tokens.KLibrary)
        if (Z) { systemBody(); return; }
        emitPlace();
        skipBlock();
    }

    systemBody()
    {
        skip();
        semicolon();
        emitNone();
        LDA savedL
        if (Z) { DEC savedH }
        DEC savedL
        LDA [saved]
        ORA #FSystem
        STA [saved]
    }

    // Type name ( params ) body | Type name { get body } | Type name [= init] ;
    typedDecl()
    {
        // look past the type and the name to see which
        LDA curL
        PHA
        LDA curH
        PHA
        skipType();
        expectName();
        kind();
        STA which
        PLA
        STA curH
        PLA
        STA curL
        LDA which
        CMP #(Tokens.TSymbol + Tokens.SLParen)
        if (Z) { typedMethod(); return; }
        CMP #(Tokens.TSymbol + Tokens.SLBrace)
        if (Z) { typedMethod(); return; }
        // a global
        LDA #KGlobal
        emit();
        typeThenName();
        LDA #(Tokens.TSymbol + Tokens.SAssign)
        accept();
        if (C)
        {
            emitPlace();
            skipExpression();
        }
        else
        {
            emitNone();
        }
        semicolon();
    }

    // Type name ( params ) body, or a property: Type name { get body }  (which: '(' or '{')
    typedMethod()
    {
        LDA #KMethod
        emit();
        // the result type's offset, then past it to the name
        kind();
        SEC
        LDA curL
        SBC startL
        STA typeL
        LDA curH
        SBC startH
        STA typeH
        skipType();
        emitName();
        LDA which
        CMP #(Tokens.TSymbol + Tokens.SLBrace)
        if (Z) { LDA #FProperty } else { LDA #0 }
        emit();
        LDA outL
        STA savedL
        LDA outH
        STA savedH                  // just after the flags (body() sets FSystem there)
        LDA typeL
        emit();
        LDA typeH
        emit();
        LDA which
        CMP #(Tokens.TSymbol + Tokens.SLBrace)
        if (Z)
        {
            LDA #0                  // no parameters
            emit();
            skip();                 // '{'
            kind();
            CMP #(Tokens.TKeyword + Tokens.KGet)
            if (NZ) { LDA #(errGet % 256) LDY #(errGet / 256) fail(); }
            skip();
            // the name and its place, 5 bytes before saved: for a set
            SEC
            LDA savedL
            SBC #5
            TAX
            LDA savedH
            SBC #0
            PHA
            PHX
            body();
            PLX
            PLA
            STX countL
            STA countH
            kind();
            CMP #(Tokens.TKeyword + Tokens.KSet)
            if (Z) { setter(); }
            LDA #(Tokens.TSymbol + Tokens.SRBrace)
            LDX #(errBody % 256)
            LDY #(errBody / 256)
            expect();
            return;
        }
        LDA savedL
        PHA
        LDA savedH
        PHA
        params();
        PLA
        STA savedH
        PLA
        STA savedL
        body();
    }

    // set body: the property's set, a method of its own (count: the get's name and place)
    setter()
    {
        LDA #KMethod
        emit();
        LDY #0
        loop
        {
            LDA [count], Y
            PHY
            emit();
            PLY
            INY
            CPY #4
            if (Z) { break; }
        }
        LDA #(FProperty | FSetter)
        emit();
        LDA outL
        STA savedL
        LDA outH
        STA savedH                  // just after the flags (body() sets FSystem there)
        emitNone();                 // no result
        LDA #1                      // one parameter: value, not ref, the property's type
        emit();
        LDA #0
        emit();
        LDA typeL
        emit();
        LDA typeH
        emit();
        LDX #0
        loop
        {
            LDA value, X
            if (Z) { break; }
            STA Names.Buffer, X
            INX
        }
        STX Names.Length
        Names.Find();
        if (NC) { LDA #(errRoom % 256) LDY #(errRoom / 256) fail(); }
        LDA ZP.ACCL
        emit();
        LDA ZP.ACCH
        emit();
        LDA savedL
        PHA
        LDA savedH
        PHA
        emitPlace();                // the 'set'
        PLA
        STA savedH
        PLA
        STA savedL
        skip();
        body();
        INC DeclsL                  // a declaration of its own
        if (Z) { INC DeclsH }
    }

    // ---- stepping over ----

    // a type: keyword type | name(.name)* | < Type > ; then [ expr? ] unless a list
    skipType()
    {
        kind();
        CMP #(Tokens.TSymbol + Tokens.SLess)
        if (Z)
        {
            skip();
            skipType();
            kind();
            CMP #(Tokens.TSymbol + Tokens.SComma)
            if (Z) { LDA #(errDict % 256) LDY #(errDict / 256) fail(); }
            LDA #(Tokens.TSymbol + Tokens.SGreater)
            LDX #(errClose % 256)
            LDY #(errClose / 256)
            expect();
            return;
        }
        CMP #Tokens.TName
        if (Z)
        {
            skip();
            loop
            {
                kind();
                CMP #(Tokens.TSymbol + Tokens.SDot)
                if (NZ) { break; }
                after();
                CMP #Tokens.TName
                if (NZ) { break; }
                skip();
                skip();
            }
        }
        else
        {
            isSimpleType();
            if (NC) { LDA #(errType % 256) LDY #(errType / 256) fail(); }
            skip();
        }
        LDA #(Tokens.TSymbol + Tokens.SLBracket)
        accept();
        if (C)
        {
            kind();
            CMP #(Tokens.TSymbol + Tokens.SRBracket)
            if (NZ) { skipExpression(); }
            LDA #(Tokens.TSymbol + Tokens.SRBracket)
            LDX #(errBracket % 256)
            LDY #(errBracket / 256)
            expect();
        }
    }

    // C set if A is a keyword that names a type
    isSimpleType()
    {
        LDX #0
        loop
        {
            LDY simpleTypes, X
            if (Z) { CLC return; }
            STY n
            CMP n
            if (Z) { SEC return; }
            INX
        }
    }

    const byte[] simpleTypes = {
        Tokens.TKeyword + Tokens.KBool, Tokens.TKeyword + Tokens.KByte, Tokens.TKeyword + Tokens.KChar,
        Tokens.TKeyword + Tokens.KUint, Tokens.TKeyword + Tokens.KInt, Tokens.TKeyword + Tokens.KLong,
        Tokens.TKeyword + Tokens.KFloat, Tokens.TKeyword + Tokens.KString, Tokens.TKeyword + Tokens.KType,
        Tokens.TKeyword + Tokens.KVariant, Tokens.TKeyword + Tokens.KFile, Tokens.TKeyword + Tokens.KDirectory,
        Tokens.TKeyword + Tokens.KDelegate, 0 };

    // an expression: to a ';', ',', ')', ']' or '}' outside brackets (or the file's end)
    skipExpression()
    {
        STZ depth
        loop
        {
            kind();
            if (Z) { return; }
            CMP #(Tokens.TSymbol + Tokens.SLParen)
            if (Z) { INC depth skip(); continue; }
            CMP #(Tokens.TSymbol + Tokens.SLBracket)
            if (Z) { INC depth skip(); continue; }
            CMP #(Tokens.TSymbol + Tokens.SLBrace)
            if (Z) { INC depth skip(); continue; }
            LDX depth
            if (Z)
            {
                CMP #(Tokens.TSymbol + Tokens.SSemicolon)
                if (Z) { return; }
                CMP #(Tokens.TSymbol + Tokens.SComma)
                if (Z) { return; }
                CMP #(Tokens.TSymbol + Tokens.SRParen)
                if (Z) { return; }
                CMP #(Tokens.TSymbol + Tokens.SRBracket)
                if (Z) { return; }
                CMP #(Tokens.TSymbol + Tokens.SRBrace)
                if (Z) { return; }
            }
            else
            {
                CMP #(Tokens.TSymbol + Tokens.SRParen)
                if (Z) { DEC depth }
                CMP #(Tokens.TSymbol + Tokens.SRBracket)
                if (Z) { DEC depth }
                CMP #(Tokens.TSymbol + Tokens.SRBrace)
                if (Z) { DEC depth }
            }
            skip();
        }
    }

    // { ... }: to its matching '}'
    skipBlock()
    {
        LDA #(Tokens.TSymbol + Tokens.SLBrace)
        LDX #(errBrace % 256)
        LDY #(errBrace / 256)
        expect();
        LDA #1
        STA depth
        loop
        {
            kind();
            if (Z) { LDA #(errBody % 256) LDY #(errBody / 256) fail(); }
            CMP #(Tokens.TSymbol + Tokens.SLBrace)
            if (Z) { INC depth }
            CMP #(Tokens.TSymbol + Tokens.SRBrace)
            if (Z)
            {
                DEC depth
                if (Z) { skip(); return; }
            }
            skip();
        }
    }

    // TOP = the line of the token at cur (its file's line marks counted); cur kept
    Line()
    {
        kind();
        LDA curL
        STA targetL
        LDA curH
        STA targetH
        LDA startL
        STA curL
        LDA startH
        STA curH
        LDA #1
        STA ZP.TOP0
        STZ ZP.TOP1
        STZ ZP.TOP2
        STZ ZP.TOP3
        loop
        {
            LDA curH
            CMP targetH
            if (Z)
            {
                LDA curL
                CMP targetL
            }
            if (C) { break; }
            LDA [cur]
            CMP #Tokens.TLine
            if (Z)
            {
                LDY #1
                LDA [cur], Y
                CLC
                ADC ZP.TOP0
                STA ZP.TOP0
                if (C) { INC ZP.TOP1 }
                CLC
                LDA curL
                ADC #2
                STA curL
                if (C) { INC curH }
                continue;
            }
            skip();
        }
        LDA targetL
        STA curL
        LDA targetH
        STA curH
    }
}
