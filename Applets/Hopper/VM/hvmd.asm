program HVMD
{
    // hvmd name: hvmf with the debugger's stub (Applets/Hopper/VM/Docs/HVM.md, "hvmd"): runs a
    // debug build (LINE before each source line) and answers the debugger over the serial port
    // (Stub.asm). The IDE puts it on the board when it debugs a Hopper program.

    #define CPU_65C02S
    #define FLOAT
    #define DEBUGGER

    uses "Loader"

    Hopper()
    {
        Loader.Run();
    }
}
