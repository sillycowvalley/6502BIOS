unit FloatInput
{
    // Reggie's Float.TryParse, as a unit a program names itself (as Input is: the board's compiler
    // reads every unit a program uses on every compile, so only a program that parses floats pays
    // for this one).

    // Digits with an optional point, then an optional exponent (e or E, an optional sign, at most
    // two digits); an optional '+' or '-' first. The first nine significant digits count: the
    // nearest float to them, scaled by the power of ten. False, and the ref left as it was, for
    // anything else or a number past a float.
    bool TryParseFloat(string content, ref float returnValue)
    {
        uint length = content.Length;
        uint i = 0;
        bool negative = false;
        if ((length > 0) && ((content[0] == '-') || (content[0] == '+')))
        {
            negative = content[0] == '-';
            i = 1;
        }
        long mantissa = 0;
        int exponent = 0;       // the power of ten the mantissa is to be scaled by
        uint digits = 0;
        uint kept = 0;          // the significant digits in the mantissa (nine at most)
        bool point = false;
        while (i < length)
        {
            char c = content[i];
            if (c == '.')
            {
                if (point)
                {
                    return false;
                }
                point = true;
            }
            else if ((c >= '0') && (c <= '9'))
            {
                digits++;
                if ((kept != 0) || (c != '0'))
                {
                    if (kept < 9)
                    {
                        mantissa = mantissa * 10 + (uint(c) - 48);
                        kept++;
                        if (point)
                        {
                            exponent--;
                        }
                    }
                    else if (!point)
                    {
                        exponent++;
                    }
                }
                else if (point)
                {
                    exponent--;
                }
            }
            else
            {
                break;
            }
            i++;
        }
        if (digits == 0)
        {
            return false;
        }
        if (i < length)
        {
            int power;
            if (!powerOf(content, i, ref power))
            {
                return false;
            }
            exponent = exponent + power;
        }
        float value = scaled(mantissa, exponent);
        if (!(value - value == 0.0))
        {
            return false;       // past a float: infinity
        }
        if (negative)
        {
            value = -value;
        }
        returnValue = value;
        return true;
    }

    // the exponent at content[i]: e or E, an optional sign, then one or two digits
    bool powerOf(string content, uint i, ref int power)
    {
        uint length = content.Length;
        char c = content[i];
        if ((c != 'e') && (c != 'E'))
        {
            return false;
        }
        i++;
        bool negative = false;
        if ((i < length) && ((content[i] == '-') || (content[i] == '+')))
        {
            negative = content[i] == '-';
            i++;
        }
        if ((i == length) || (i + 2 < length))
        {
            return false;
        }
        int e = 0;
        while (i < length)
        {
            c = content[i];
            if ((c < '0') || (c > '9'))
            {
                return false;
            }
            e = e * 10 + int(uint(c) - 48);
            i++;
        }
        if (negative)
        {
            e = -e;
        }
        power = e;
        return true;
    }

    // mantissa times ten to the exponent, by up to 10^10 at a time (exact as a float), so no step
    // overflows on the way
    float scaled(long mantissa, int exponent)
    {
        float value = float(mantissa);
        if (mantissa == 0)
        {
            return value;
        }
        uint count;
        if (exponent < 0)
        {
            count = uint(-exponent);
        }
        else
        {
            count = uint(exponent);
        }
        while (count != 0)
        {
            uint step = count;
            if (step > 10)
            {
                step = 10;
            }
            float scale = 1.0;
            for (uint k = 0; k < step; k++)
            {
                scale = scale * 10.0;
            }
            if (exponent < 0)
            {
                value = value / scale;
            }
            else
            {
                value = value * scale;
            }
            count = count - step;
        }
        return value;
    }
}
