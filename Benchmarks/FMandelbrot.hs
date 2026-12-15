program FMandelbrot
{
    uses "/Source/System/System"
    uses "/Source/System/IO"

    // The Mandelbrot set in floating point over 128 x 64 points: Applets/C/Samples/fmandel.c's
    // arithmetic, point for point (z = z * z + c up to 24 times), but with no OLED to draw on:
    // it prints how many points never escape. A program that uses float runs in hvmf (vm hands
    // it on); Benchmarks/README.md has the figures.

    Hopper()
    {
        uint inside = 0;
        for (int py = 0; py < 64; py++)
        {
            float cy = (py - 32) * 0.0390625;          // -1.25 .. 1.25 over 64 rows
            for (int px = 0; px < 128; px++)
            {
                float cx = px * 0.0234375 - 2.1;       // -2.1 .. 0.9 over 128 columns
                float zx = 0;
                float zy = 0;
                byte n = 0;
                while (n < 24)
                {
                    float xx = zx * zx;
                    float yy = zy * zy;
                    if (xx + yy > 4.0)
                    {
                        break;
                    }
                    zy = 2.0 * zx * zy + cy;
                    zx = xx - yy + cx;
                    n++;
                }
                if (n == 24)
                {
                    inside++;
                }
            }
        }
        IO.WriteLn(inside.ToString() + " points inside");
    }
}
