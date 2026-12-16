unit Byte
{
    // byte's members.

    string ToString(byte this) system;

    // content's decimal digits as a byte: false, and returnValue as it was, if anything else is
    // there or the number is past 255.
    bool TryParse(string content, ref byte returnValue)
    {
        uint value;
        if (!UInt.TryParse(content, ref value) || (value > 255))
        {
            return false;
        }
        returnValue = byte(value);
        return true;
    }

    char ToHex(byte this)
    {
        if (this < 10)
        {
            return char(this + 48);
        }
        return char(this + 55);
    }
}
