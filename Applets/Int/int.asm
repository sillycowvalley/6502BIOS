program Int
{
    // int: Integer BASIC, after Steve Wozniak's for the Apple II, with the rules of Ken's
    // /usr/bin/int (TTLSim). Written fresh from Apple's manual and Ken's notes: no part of the
    // Apple ROM is copied. Applets/Int/Docs/Int.md says what is in it.
    //
    //   int          the > prompt
    //   int NAME     loads NAME (NAME.int if it has no '.'), runs it and leaves

    #define CPU_65C02S
    #define APPLE_IO        // the Apple II's keyboard and CALL -936 (Board, Eval.Peek)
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

    Hopper() { Interp.Start(); }
}
