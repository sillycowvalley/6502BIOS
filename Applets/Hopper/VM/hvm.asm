program HVM
{
    // hvm name: loads the Hopper program name (hasm or the IDE's Hopper compiler writes it) and
    // runs it (Applets/Hopper/VM/Docs/HVM.md). A program that needs the float part is handed to
    // hvmf (hvmf.asm).

    #define CPU_65C02S

    uses "Loader"

    Hopper()
    {
        Loader.Run();
    }
}
