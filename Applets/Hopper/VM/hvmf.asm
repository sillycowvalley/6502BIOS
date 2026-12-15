program HVMF
{
    // hvmf name: hvm with the float part (Applets/Hopper/VM/Docs/HVM.md): the float instructions
    // behind EXT and the float services, over System/Float.asm. hvm hands it a program that needs them.

    #define CPU_65C02S
    #define FLOAT

    uses "Loader"

    Hopper()
    {
        Loader.Run();
    }
}
