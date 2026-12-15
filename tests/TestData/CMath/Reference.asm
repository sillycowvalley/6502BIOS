// Builds CMathReference.asm for CMathDivideTests, which calls its methods directly.
program Reference
{
    #define CPU_65C02S

    uses "../../../Applets/C/Runtime/CZP"
    uses "CMathReference"

    Hopper()
    {
        CMath.Div16();
        CMath.Mod16();
        CMath.Div32();
        CMath.Mod32();
        CMath.Mul32();
    }
}
