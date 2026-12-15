program VMF
{
    // vmf name: vm with the float part (Applets/VM/Docs/VM.md): the float instructions behind
    // EXT and the float services, over System/Float.asm. vm hands it a program that needs them.

    #define CPU_65C02S
    #define FLOAT

    uses "Loader"

    Hopper()
    {
        Loader.Run();
    }
}
