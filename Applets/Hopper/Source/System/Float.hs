unit Float
{
    // float's members. A float is IEEE single (System/Float.asm's, the board's), about 7
    // significant digits; its arithmetic is the float part's instructions, so a program that
    // uses float runs in hvmf (hvm hands it on). x / 0 is infinity, 0 / 0 is NaN; a cast to an
    // integer type goes toward zero and faults 0x08 past a long, 0x0D past the type.

    const float Pi = 3.14159265;

    // The text with the given digits after the point (at most 9), rounded half away from zero
    string ToString(float this, byte digits) system;

    // The text with up to 6 digits after the point, the zeros that end it dropped
    string ToString(float this)
    {
        string text = ToString(this, 6);
        uint length = text.Length;
        bool point = false;
        for (uint i = 0; i < length; i++)
        {
            if (text[i] == '.')
            {
                point = true;
                break;
            }
        }
        if (!point)
        {
            return text;                // nan, inf, -inf
        }
        while (text[length - 1] == '0')
        {
            length--;
        }
        if (text[length - 1] == '.')
        {
            length--;
        }
        text = text.Substring(0, length);
        if (text == "-0")
        {
            return "0";
        }
        return text;
    }

    float Abs(float value)
    {
        if (value < 0)
        {
            return -value;
        }
        return value;
    }

    float Min(float a, float b)
    {
        if (a < b)
        {
            return a;
        }
        return b;
    }

    float Max(float a, float b)
    {
        if (a > b)
        {
            return a;
        }
        return b;
    }

    // Newton's method; NaN for a negative value
    float Sqrt(float value)
    {
        if (value < 0)
        {
            return 0.0 / 0.0;
        }
        if (value == 0)
        {
            return 0;
        }
        float x = value;
        if (x < 1)
        {
            x = 1;
        }
        for (byte i = 0; i < 40; i++)
        {
            float next = (x + value / x) / 2;
            if (next == x)
            {
                break;
            }
            x = next;
        }
        return x;
    }

    float Radians(float angle)
    {
        return angle * Pi / 180;
    }

    float Degrees(float angle)
    {
        return angle * 180 / Pi;
    }
}
