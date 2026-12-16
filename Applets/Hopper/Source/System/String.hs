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

    bool StartsWith(string this, string pattern)
    {
        uint length = pattern.Length;
        if (length > this.Length)
        {
            return false;
        }
        for (uint i = 0; i < length; i++)
        {
            if (this[i] != pattern[i])
            {
                return false;
            }
        }
        return true;
    }

    bool EndsWith(string this, char pattern)
    {
        uint length = this.Length;
        return (length > 0) && (this[length - 1] == pattern);
    }

    bool EndsWith(string this, string pattern)
    {
        uint length = pattern.Length;
        uint thisLength = this.Length;
        if (length > thisLength)
        {
            return false;
        }
        uint start = thisLength - length;
        for (uint i = 0; i < length; i++)
        {
            if (this[start + i] != pattern[i])
            {
                return false;
            }
        }
        return true;
    }

    // The first pattern at or after searchIndex: true and its place in index, else false (index
    // as it was)
    bool IndexOf(string this, char pattern, uint searchIndex, ref uint index)
    {
        uint length = this.Length;
        for (uint i = searchIndex; i < length; i++)
        {
            if (this[i] == pattern)
            {
                index = i;
                return true;
            }
        }
        return false;
    }

    bool IndexOf(string this, char pattern, ref uint index)
    {
        return IndexOf(this, pattern, 0, ref index);
    }

    bool IndexOf(string this, string pattern, ref uint index)
    {
        uint length = pattern.Length;
        uint thisLength = this.Length;
        if (length > thisLength)
        {
            return false;
        }
        uint last = thisLength - length;
        for (uint i = 0; i <= last; i++)
        {
            bool found = true;
            for (uint j = 0; j < length; j++)
            {
                if (this[i + j] != pattern[j])
                {
                    found = false;
                    break;
                }
            }
            if (found)
            {
                index = i;
                return true;
            }
        }
        return false;
    }

    bool Contains(string this, char needle)
    {
        uint index;
        return IndexOf(this, needle, 0, ref index);
    }

    bool Contains(string this, string needle)
    {
        uint index;
        return IndexOf(this, needle, ref index);
    }

    // Without the spaces, tabs and line ends at its start (TrimLeft), its end (TrimRight) or both
    string TrimLeft(string this)
    {
        uint length = this.Length;
        uint start = 0;
        while ((start < length) && (this[start] <= ' '))
        {
            start++;
        }
        return Substring(this, start);
    }

    string TrimRight(string this)
    {
        uint length = this.Length;
        while ((length > 0) && (this[length - 1] <= ' '))
        {
            length--;
        }
        return Substring(this, 0, length);
    }

    string Trim(string this)
    {
        return TrimLeft(TrimRight(this));
    }

    string ToUpper(string this)
    {
        string result;
        uint length = this.Length;
        for (uint i = 0; i < length; i++)
        {
            result = result + Char.ToUpper(this[i]);
        }
        return result;
    }

    string ToLower(string this)
    {
        string result;
        uint length = this.Length;
        for (uint i = 0; i < length; i++)
        {
            result = result + Char.ToLower(this[i]);
        }
        return result;
    }

    // Each pattern as replace
    string Replace(string this, char pattern, char replace)
    {
        string result;
        uint length = this.Length;
        for (uint i = 0; i < length; i++)
        {
            char c = this[i];
            if (c == pattern)
            {
                c = replace;
            }
            result = result + c;
        }
        return result;
    }

    string Replace(string this, string pattern, string replace)
    {
        uint length = pattern.Length;
        if (length == 0)
        {
            return this;
        }
        string result;
        uint thisLength = this.Length;
        uint i = 0;
        while (i < thisLength)
        {
            bool found = i + length <= thisLength;
            for (uint j = 0; found && (j < length); j++)
            {
                if (this[i + j] != pattern[j])
                {
                    found = false;
                }
            }
            if (found)
            {
                result = result + replace;
                i = i + length;
            }
            else
            {
                result = result + this[i];
                i++;
            }
        }
        return result;
    }

    // Ordinal: less than 0, 0 or more than 0 as left comes before, with or after right
    int Compare(string left, string right)
    {
        uint leftLength = left.Length;
        uint rightLength = right.Length;
        uint i = 0;
        while ((i < leftLength) && (i < rightLength))
        {
            int difference = int(left[i]) - int(right[i]);
            if (difference != 0)
            {
                return difference;
            }
            i++;
        }
        if (leftLength < rightLength)
        {
            return -1;
        }
        if (leftLength > rightLength)
        {
            return 1;
        }
        return 0;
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
