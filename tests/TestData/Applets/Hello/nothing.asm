// Does nothing and returns to the BIOS prompt. Used by the tests as a stand-in for a program a
// command chains to (HcTests: hc chains hc2, which those tests leave out to look at name.hsy).
program Nothing
{
    #define CPU_65C02S

    uses "../../../../Applets/System/Definitions"

    Hopper()
    {
    }
}
