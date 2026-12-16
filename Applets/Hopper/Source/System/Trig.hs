unit Trig
{
    // Sines, cosines and angles for float (Reggie's Float.Sin, Cos and ATan2), in a unit a
    // program names itself so a program without it compiles as it did, called with the unit's
    // name. Hopper code on the float instructions (hvmf): polynomials after the angle is brought
    // into range, good to about 1e-6, about 3-6 ms a call.
    uses "/Source/System/Float"

    // the sine of an angle in radians
    float Sin(float angle)
    {
        long turns = long(angle * 0.15915494);       // whole turns (1 / 2pi) away from 0
        float t = float(turns);
        float x = (angle - t * 6.28125) - t * 0.0019353072;   // 2pi in two parts: the first exact
        if (x > 3.1415927)
        {
            x = x - 6.2831855;
        }
        if (x < -3.1415927)
        {
            x = x + 6.2831855;
        }
        if (x > 1.5707964)                          // sin(pi - x) = sin(x)
        {
            x = 3.1415927 - x;
        }
        if (x < -1.5707964)
        {
            x = -3.1415927 - x;
        }
        float x2 = x * x;                           // the series to x^13, |x| <= pi/2
        return x * (1.0 - x2 * 0.16666667 * (1.0 - x2 * 0.05 * (1.0 - x2 * 0.023809524 * (1.0 - x2 * 0.013888889
            * (1.0 - x2 * 0.0090909094 * (1.0 - x2 * 0.0064102565))))));
    }

    // the cosine of an angle in radians
    float Cos(float angle)
    {
        return Sin(angle + 1.5707964);
    }

    // the angle of the point (x, y) from the x axis, in radians: -pi to pi
    float ATan2(float y, float x)
    {
        if (x == 0.0)
        {
            if (y > 0.0)
            {
                return 1.5707964;
            }
            if (y < 0.0)
            {
                return -1.5707964;
            }
            return 0.0;
        }
        float z = y / x;
        float a;
        if (Float.Abs(z) > 1.0)
        {
            a = aTan(1.0 / z);
            if (z > 0.0)
            {
                a = 1.5707964 - a;
            }
            else
            {
                a = -1.5707964 - a;
            }
        }
        else
        {
            a = aTan(z);
        }
        if (x < 0.0)
        {
            if (y < 0.0)
            {
                return a - 3.1415927;
            }
            return a + 3.1415927;
        }
        return a;
    }

    // the angle whose tangent is z, |z| <= 1: z halved twice in angle (atan z = 2 atan(z / (1 +
    // sqrt(1 + z^2)))) to |z| <= tan(pi/16), then the series to z^11
    float aTan(float z)
    {
        z = z / (1.0 + Float.Sqrt(1.0 + z * z));
        z = z / (1.0 + Float.Sqrt(1.0 + z * z));
        float z2 = z * z;
        return 4.0 * z * (1.0 - z2 * (0.33333334 - z2 * (0.2 - z2 * (0.14285715 - z2 * (0.11111111 - z2 * 0.09090909)))));
    }
}
