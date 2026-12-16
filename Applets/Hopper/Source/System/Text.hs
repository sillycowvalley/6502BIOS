unit Text
{
    // String's further members (Reggie's String), in a unit a program names itself so a program
    // without it compiles as it did, called with the unit's name: Text.Trim(s), Text.IndexOf(s,
    // 'x', ref i). Each answers a new string where it answers one; the comparisons are ordinal.
    uses "/Source/System/Char"
    uses "/Source/System/String"

    bool StartsWith(string text, string pattern)
    {
        uint length = pattern.Length;
        if (length > text.Length)
        {
            return false;
        }
        for (uint i = 0; i < length; i++)
        {
            if (text[i] != pattern[i])
            {
                return false;
            }
        }
        return true;
    }

    bool EndsWith(string text, char pattern)
    {
        uint length = text.Length;
        return (length > 0) && (text[length - 1] == pattern);
    }

    bool EndsWith(string text, string pattern)
    {
        uint length = pattern.Length;
        uint textLength = text.Length;
        if (length > textLength)
        {
            return false;
        }
        uint start = textLength - length;
        for (uint i = 0; i < length; i++)
        {
            if (text[start + i] != pattern[i])
            {
                return false;
            }
        }
        return true;
    }

    // The first pattern at or after searchIndex: true and its place in index, else false (index
    // as it was)
    bool IndexOf(string text, char pattern, uint searchIndex, ref uint index)
    {
        uint length = text.Length;
        for (uint i = searchIndex; i < length; i++)
        {
            if (text[i] == pattern)
            {
                index = i;
                return true;
            }
        }
        return false;
    }

    bool IndexOf(string text, char pattern, ref uint index)
    {
        return IndexOf(text, pattern, 0, ref index);
    }

    bool IndexOf(string text, string pattern, ref uint index)
    {
        uint length = pattern.Length;
        uint textLength = text.Length;
        if (length > textLength)
        {
            return false;
        }
        uint last = textLength - length;
        for (uint i = 0; i <= last; i++)
        {
            bool found = true;
            for (uint j = 0; j < length; j++)
            {
                if (text[i + j] != pattern[j])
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

    bool Contains(string text, char needle)
    {
        uint index;
        return IndexOf(text, needle, 0, ref index);
    }

    bool Contains(string text, string needle)
    {
        uint index;
        return IndexOf(text, needle, ref index);
    }

    // Without the spaces, tabs and line ends at its start (TrimLeft), its end (TrimRight) or both
    string TrimLeft(string text)
    {
        uint length = text.Length;
        uint start = 0;
        while ((start < length) && (text[start] <= ' '))
        {
            start++;
        }
        return text.Substring(start);
    }

    string TrimRight(string text)
    {
        uint length = text.Length;
        while ((length > 0) && (text[length - 1] <= ' '))
        {
            length--;
        }
        return text.Substring(0, length);
    }

    string Trim(string text)
    {
        return TrimLeft(TrimRight(text));
    }

    string ToUpper(string text)
    {
        string result;
        uint length = text.Length;
        for (uint i = 0; i < length; i++)
        {
            result = result + Char.ToUpper(text[i]);
        }
        return result;
    }

    string ToLower(string text)
    {
        string result;
        uint length = text.Length;
        for (uint i = 0; i < length; i++)
        {
            result = result + Char.ToLower(text[i]);
        }
        return result;
    }

    // Each pattern as replace
    string Replace(string text, char pattern, char replace)
    {
        string result;
        uint length = text.Length;
        for (uint i = 0; i < length; i++)
        {
            char c = text[i];
            if (c == pattern)
            {
                c = replace;
            }
            result = result + c;
        }
        return result;
    }

    string Replace(string text, string pattern, string replace)
    {
        uint length = pattern.Length;
        if (length == 0)
        {
            return text;
        }
        string result;
        uint textLength = text.Length;
        uint i = 0;
        while (i < textLength)
        {
            bool found = i + length <= textLength;
            for (uint j = 0; found && (j < length); j++)
            {
                if (text[i + j] != pattern[j])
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
                result = result + text[i];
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
}
