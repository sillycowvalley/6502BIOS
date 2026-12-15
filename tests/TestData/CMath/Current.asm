// Builds the C runtime's CMath and CMath32 (Applets/C/Runtime) for CMathDivideTests, which calls their methods directly.
program Current
{
    #define CPU_65C02S

    uses "../../../Applets/C/Runtime/CZP"
    uses "../../../Applets/C/Runtime/CMath"
    uses "../../../Applets/C/Runtime/CMath32"

    Hopper()
    {
        CMath.Div16();
        CMath.Mod16();
        CMath.Mul16();
        CMath.Div16U();
        CMath.Mod16U();
        CMath.Mul16U();
        CMath32.Div();
        CMath32.Mod();
        CMath32.Mul();
    }
}
