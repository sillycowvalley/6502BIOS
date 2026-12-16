unit Char
{
    // char's members: a char is 0 to 255, its classes and case ASCII's.

    const char EOL = char(0x0A);
    const char Escape = char(0x1B);
    const char Formfeed = char(0x0C);
    const char Backspace = char(0x08);
    const char Break = char(0x03);
    const char Tab = char(0x09);

    string ToString(char this)
    {
        return "" + this;
    }

    bool IsDigit(char this)
    {
        return (this >= '0') && (this <= '9');
    }

    bool IsUpper(char this)
    {
        return (this >= 'A') && (this <= 'Z');
    }

    bool IsLower(char this)
    {
        return (this >= 'a') && (this <= 'z');
    }

    bool IsLetter(char this)
    {
        return IsUpper(this) || IsLower(this);
    }

    bool IsLetterOrDigit(char this)
    {
        return IsLetter(this) || IsDigit(this);
    }

    bool IsHexDigit(char this)
    {
        return IsDigit(this) || ((this >= 'A') && (this <= 'F')) || ((this >= 'a') && (this <= 'f'));
    }

    bool IsWhitespace(char this)
    {
        return (this == ' ') || (this == Tab) || (this == EOL) || (this == Formfeed) || (this == char(0x0D));
    }

    char ToUpper(char this)
    {
        if (IsLower(this))
        {
            return char(byte(this) - 32);
        }
        return this;
    }

    char ToLower(char this)
    {
        if (IsUpper(this))
        {
            return char(byte(this) + 32);
        }
        return this;
    }
}
