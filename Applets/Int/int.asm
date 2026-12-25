program Int
{
    // int: Integer BASIC, after Steve Wozniak's for the Apple II, with the rules of Ken's
    // /usr/bin/int (TTLSim). Written fresh from Apple's manual and Ken's notes: no part of the
    // Apple ROM is copied. Applets/Int/Docs/Int.md says what is in it.
    //
    //   int          the > prompt
    //   int NAME     loads NAME (NAME.int if it has no '.'), runs it and leaves

    #define CPU_65C02S
    #define SMALLCODE

    uses "../System/Definitions"
    uses "../System/File"

    uses "Basic"
    uses "Console"
    uses "Tokens"
    uses "Store"
    uses "Vars"
    uses "Eval"
    uses "Strings"
    uses "Interp"
    uses "Flow"
    uses "Board"
    uses "Disk"

    Hopper()
    {
        LDX #(Basic.lastZP - Basic.firstZP + 1)     // the zero page holds what the last program left
        loop
        {
            STZ Basic.firstZP - 1, X
            DEX
            if (Z) { break; }
        }
        STZ Basic.PlaceH + Basic.cont
        TSX
        STX Basic.savedSP
        LDA ZP.HEAPSTART                    // the workspace: the page after the program, and up
        STA Basic.lomemH
        LDA #(Basic.Top / 256)
        STA Basic.himemH
        LDA #(Basic.LineA / 256)
        STA Basic.tokH
        Store.New();
        LDA #1
        LDX # SysCall.ArgGet
        Console.System();
        if (C)                              // int NAME
        {
            SMB3 Basic.flags
            LDA ZP.STRL
            STA Basic.lpL
            LDA ZP.STRH
            STA Basic.lpH
            LDY #0xFF
            Disk.Name();
            Disk.LoadNamed();
            Flow.First();
            Interp.Run();
            return;
        }
        Interp.Ready();
    }
}
