program HVMF
{
    // hvmf name: hvm with the float part (Applets/Hopper/VM/Docs/HVM.md): the float instructions
    // behind EXT and the float services, over System/Float.asm. hvm hands it a program that needs them.

    #define CPU_65C02S
    #define SMALLCODE       // packed: Docs/Assembler.md, Small code
    #define FLOAT
    #define FAST_FloatMul   // its floats and integer maths fast: without, FMandelbrot takes 15% longer
    #define FAST_FloatSq
    #define FAST_FloatAdd
    #define FAST_IntMath

    uses "Loader"

    Hopper()
    {
        Loader.Run();
    }
}
