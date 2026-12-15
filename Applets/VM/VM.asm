program VM
{
    // vm name: loads the Hopper VM program name (the VM flag; vasm or the IDE's Hopper compiler
    // writes it) and runs it (Applets/VM/Docs/VM.md). The shell runs a VM program typed by its
    // name through here. A program that needs the float part is handed to vmf (VMF.asm).

    #define CPU_65C02S

    uses "Loader"

    Hopper()
    {
        Loader.Run();
    }
}
