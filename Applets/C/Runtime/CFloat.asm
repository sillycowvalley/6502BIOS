unit CFloat
{
    // The C runtime's floats (Applets/C/Docs/CC.md): float is IEEE single precision, done by
    // Applets/System/Float.asm (on the board /usr/include/system/float.asm), which uses only
    // FloatPrint.asm beside it, and + - * by its faster FloatAdd and FloatMul (FloatMul's first
    // multiply takes 2K of the heap for its tables). These wrappers keep a value in TOP: + - *
    // write NEXT op TOP to TOP themselves, / and the conversions work in NEXT and copy it. The
    // compares (Float.LT ...) are called directly: NEXT op TOP, C set if it holds.
    uses "CZP"
    uses "../../System/Float"
    uses "../../System/FloatMul"
    uses "../../System/FloatAdd"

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

    // TOP = NEXT op TOP (Float writes the result to TOP itself)
    Add() { LDX # Float.ToTop  FloatAdd.AddTo(); }
    Sub() { LDX # Float.ToTop  FloatAdd.SubTo(); }
    Mul() { LDX # Float.ToTop  FloatMul.MulTo(); }
    Div() { Float.Div(); nextToTop(); }

    // printf's %f: prints the float in TOP with A digits after the point
    Print()
    {
        Float.Print();
    }

    topToNext()
    {
        LDA ZP.TOP0
        STA ZP.NEXT0
        LDA ZP.TOP1
        STA ZP.NEXT1
        LDA ZP.TOP2
        STA ZP.NEXT2
        LDA ZP.TOP3
        STA ZP.NEXT3
    }

    nextToTop()
    {
        LDA ZP.NEXT0
        STA ZP.TOP0
        LDA ZP.NEXT1
        STA ZP.TOP1
        LDA ZP.NEXT2
        STA ZP.TOP2
        LDA ZP.NEXT3
        STA ZP.TOP3
    }
}
