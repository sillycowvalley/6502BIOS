unit String
{
    // string's members: a string is a value, so a member that answers a string answers a
    // new one. s.Length, s[i] and s + t are the language's own instructions.

    bool IsEmpty
    {
        get
        {
            return this.Length == 0;
        }
    }

    bool StartsWith(string this, char pattern)
    {
        return (this.Length > 0) && (this[0] == pattern);
    }

    string Substring(string this, uint start)
    {
        string result;
        uint length = this.Length;
        for (uint i = start; i < length; i++)
        {
            result = result + this[i];
        }
        return result;
    }

    string Substring(string this, uint start, uint count)
    {
        string result;
        uint length = this.Length;
        uint i = start;
        while ((i < length) && (count > 0))
        {
            result = result + this[i];
            i++;
            count--;
        }
        return result;
    }
}
