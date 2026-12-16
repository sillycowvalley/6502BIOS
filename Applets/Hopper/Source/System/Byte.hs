unit Byte
{
    // byte's members.

    string ToString(byte this) system;

    char ToHex(byte this)
    {
        if (this < 10)
        {
            return char(this + 48);
        }
        return char(this + 55);
    }
}
