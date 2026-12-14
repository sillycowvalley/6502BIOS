unit CFloat
{
    // The C runtime's floats (Applets/C/Docs/CC.md): float is IEEE single precision, done by
    // Applets/System/Float.asm (on the board /usr/include/system/float.asm), which uses no
    // other unit. These wrappers keep a value in TOP: Float works on NEXT op TOP into NEXT.
    // The compares (Float.LT ...) are called directly: NEXT op TOP, C set if it holds.
    uses "CZP"
    uses "../../System/Float"

    // TOP = the long in TOP as a float
    FromLong()
    {
        topToNext();
        Float.FromLong();
        nextToTop();
    }

    // TOP = the float in TOP as a long, toward zero
    ToLong()
    {
        topToNext();
        Float.ToLong();
        nextToTop();
    }

    // TOP = NEXT op TOP
    Add() { Float.Add(); nextToTop(); }
    Sub() { Float.Sub(); nextToTop(); }
    Mul() { Float.Mul(); nextToTop(); }
    Div() { Float.Div(); nextToTop(); }

    // printf's %f: prints the float in TOP with A digits after the point
    Print()
    {
        Float.Print();
    }

    topToNext()
    {
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA ZP.NEXT0, X
            DEX
            if (MI) { break; }
        }
    }

    nextToTop()
    {
        LDX #3
        loop
        {
            LDA ZP.NEXT0, X
            STA ZP.TOP0, X
            DEX
            if (MI) { break; }
        }
    }
}
