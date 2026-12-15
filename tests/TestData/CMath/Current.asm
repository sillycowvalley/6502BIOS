// Builds the C runtime's CMath (Applets/C/Runtime) for CMathDivideTests, which calls its methods directly.
program Current
{
    #define CPU_65C02S

    uses "../../../Applets/C/Runtime/CZP"
    uses "../../../Applets/C/Runtime/CMath"

    Hopper()
    {
        CMath.Div16();
        CMath.Mod16();
        CMath.Mul16();
        CMath.Div16U();
        CMath.Mod16U();
        CMath.Mul16U();
        CMath.Div32();
        CMath.Mod32();
        CMath.Mul32();
    }
}
