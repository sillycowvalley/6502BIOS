program Int
{
    // int: Integer BASIC, after Steve Wozniak's for the Apple II, with the rules of Ken's
    // /usr/bin/int (TTLSim). Written fresh from Apple's manual and Ken's notes: no part of the
    // Apple ROM is copied. Applets/Int/Docs/Int.md says what is in it.
    //
    //   int          the > prompt
    //   int NAME     loads NAME (NAME.int if it has no '.'), runs it and leaves

    #define CPU_65C02S

    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Print"
    uses "../System/Serial"
    uses "../System/GPIO"
    uses "../System/Time"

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
        LDX #0x59                           // the zero page holds what the last program left
        loop
        {
            STZ 0x00, X
            INX
            CPX #0xDF
            if (Z) { break; }
        }
        STZ Basic.ValuesL                   // the string of a name not DIMmed: no room,
        STZ Basic.ValuesL + 1               // no length
        TSX
        STX Basic.savedSP
        Memory.Maximum();                   // all the heap, up to 0xE000
        Memory.AllocateRaw();
        LDA ZP.IDXL
        STA Basic.lomemL
        STA Basic.claimL
        LDA ZP.IDXH
        STA Basic.lomemH
        STA Basic.claimH
        LDA #(Basic.Top / 256)
        STA Basic.himemH
        LDA #(Basic.LineA / 256)
        STA Basic.tokH
        Store.New();
        Args.Count();
        CMP #2
        if (C)                              // int NAME
        {
            SMB3 Basic.flags
            LDA #1
            Args.GetArg();
            Disk.Name();
            Disk.LoadNamed();
            Flow.First();
            Interp.Run();
        }
        Interp.Ready();
    }
}
