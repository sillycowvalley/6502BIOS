program Mandelbrot
{
    uses "/Source/System/System"
    uses "/Source/System/IO"

    // The Mandelbrot set in characters, 79 columns by 25 rows, in whole numbers: the integer
    // Mandelbrot of Gordon's TinyBasic, the picture Benchmarks/Mandelbrot.asm and mandel.c draw.
    // Reggie-16's listing (TTLSim, usr/src/hopper/mandelbrot.hs), unchanged but for this comment;
    // the IDE's compiler builds it and vm runs it (Benchmarks/README.md).
    //
    // A number is held in fiftieths, 50 being 1. Column x and row y are the point
    // c = x*229/100 + y*416/100 i, and z = z*z + c from z = c until z is outside the circle of
    // radius about 2, or 16 times; the character is the count, and a point that stays inside is a
    // blank. z*z's 2ab is 2(a*q + a*s/50), with b = 50q + s, so that no product passes 32767.

    Hopper()
    {
        string glyphs = ".,'~=+:;*%&$OXB#";
        int x;
        int y;
        int a;
        int b;
        int c;
        int d;
        int n;
        int p;
        int q;
        int s;
        int t;

        for (y = -12; y <= 12; y++)
        {
            for (x = -49; x <= 29; x++)
            {
                c = x * 229 / 100;
                d = y * 416 / 100;
                a = c;
                b = d;
                n = 0;
                while (n < 16)
                {
                    q = b / 50;
                    s = b - q * 50;
                    t = (a * a - b * b) / 50 + c;
                    b = 2 * (a * q + a * s / 50) + d;
                    a = t;
                    p = a / 50;
                    q = b / 50;
                    if (p * p + q * q >= 5)
                    {
                        break;
                    }
                    n++;
                }
                if (n < 16)
                {
                    IO.Write(glyphs[n]);
                }
                else
                {
                    IO.Write(' ');
                }
            }
            IO.WriteLn();
        }
    }
}
