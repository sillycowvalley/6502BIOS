program Hd
{
    // hd name: the Hopper debugger (Docs/Man/man1/hd.1): hvmf's loader and runtime with DEBUG,
    // and Debugger.asm's front end, which stops the program at its source lines (its line map,
    // name.hsm, from hc -g). hd -l name offset: the source line of an instruction; hvm chains it
    // after a fault.

    #define CPU_65C02S
    #define FLOAT
    #define DEBUG

    uses "Loader"

    Hopper()
    {
        Debugger.Arguments();           // C set: done (-l, or the usage)
        if (C) { return; }
        Loader.Run();
    }
}
