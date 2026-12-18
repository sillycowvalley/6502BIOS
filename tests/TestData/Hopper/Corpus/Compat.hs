unit Compat
{
    // The parts of the original Hopper library (sillycowvalley/hopper's Source/System) that the
    // corpus's programs use and this library does not have, as plain methods written in Hopper
    // (the originals' string methods are mostly native). The ports call them as Compat.Name(s, ...)
    // where the originals call s.Name(...). Corpus only (OpcodeAuditTests): not a library unit.
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/File"

    bool StartsWith(string s, string pattern)
    {
        uint n = pattern.Length;
        if (n > s.Length) { return false; }
        for (uint i = 0; i < n; i++)
        {
            if (s[i] != pattern[i]) { return false; }
        }
        return true;
    }

    bool StartsWith(string s, char pattern)
    {
        return s.StartsWith(pattern);
    }

    bool EndsWith(string s, char pattern)
    {
        uint n = s.Length;
        if (n == 0) { return false; }
        return s[n - 1] == pattern;
    }

    bool EndsWith(string s, string pattern)
    {
        uint n = pattern.Length;
        uint length = s.Length;
        if (n > length) { return false; }
        uint offset = length - n;
        for (uint i = 0; i < n; i++)
        {
            if (s[offset + i] != pattern[i]) { return false; }
        }
        return true;
    }

    bool Contains(string s, char needle)
    {
        uint index;
        return IndexOf(s, needle, ref index);
    }

    bool Contains(string s, string needle)
    {
        uint index;
        return IndexOf(s, needle, ref index);
    }

    bool IndexOf(string s, char pattern, ref uint index)
    {
        return IndexOf(s, pattern, 0, ref index);
    }

    bool IndexOf(string s, char pattern, uint searchIndex, ref uint index)
    {
        uint length = s.Length;
        for (uint i = searchIndex; i < length; i++)
        {
            if (s[i] == pattern)
            {
                index = i;
                return true;
            }
        }
        return false;
    }

    bool IndexOf(string s, string pattern, ref uint index)
    {
        return IndexOf(s, pattern, 0, ref index);
    }

    bool IndexOf(string s, string pattern, uint startIndex, ref uint index)
    {
        uint length = s.Length;
        uint n = pattern.Length;
        if (n == 0) { index = startIndex; return true; }
        if (n > length) { return false; }
        uint last = length - n;
        for (uint i = startIndex; i <= last; i++)
        {
            bool match = true;
            for (uint j = 0; j < n; j++)
            {
                if (s[i + j] != pattern[j]) { match = false; break; }
            }
            if (match)
            {
                index = i;
                return true;
            }
        }
        return false;
    }

    bool LastIndexOf(string s, char pattern, ref uint index)
    {
        uint i = s.Length;
        while (i > 0)
        {
            i--;
            if (s[i] == pattern)
            {
                index = i;
                return true;
            }
        }
        return false;
    }

    string Replace(string s, char pattern, char replace)
    {
        string result;
        uint length = s.Length;
        for (uint i = 0; i < length; i++)
        {
            char c = s[i];
            if (c == pattern) { c = replace; }
            result = result + c;
        }
        return result;
    }

    string Replace(string s, string pattern, string replace)
    {
        uint n = pattern.Length;
        if (n == 0) { return s; }
        string result;
        uint length = s.Length;
        uint i = 0;
        while (i < length)
        {
            bool match = (i + n <= length);
            if (match)
            {
                for (uint j = 0; j < n; j++)
                {
                    if (s[i + j] != pattern[j]) { match = false; break; }
                }
            }
            if (match)
            {
                result = result + replace;
                i = i + n;
            }
            else
            {
                result = result + s[i];
                i++;
            }
        }
        return result;
    }

    // String.Build: appended to, or emptied
    Build(ref string s, string append)
    {
        s = s + append;
    }

    Build(ref string s, char append)
    {
        s = s + append;
    }

    Build(ref string s)
    {
        s = "";
    }

    BuildFront(ref string s, char front)
    {
        s = front + s;
    }

    // File.CRC16: the file's CRC-16/XMODEM (polynomial 0x1021)
    uint CRC16(string path)
    {
        uint crc = 0;
        file f = File.Open(path);
        loop
        {
            byte b = f.Read();
            if (!f.IsValid()) { break; }
            crc = crc ^ (uint(b) << 8);
            for (byte i = 0; i < 8; i++)
            {
                if ((crc & 0x8000) != 0) { crc = ((crc << 1) ^ 0x1021) & 0xFFFF; }
                else { crc = (crc << 1) & 0xFFFF; }
            }
        }
        return crc;
    }

    string Pad(string s, char padding, uint width)
    {
        string result = s;
        while (result.Length < width) { result = result + padding; }
        return result;
    }

    <string> Split(string s, char separator)
    {
        <string> parts;
        string part;
        uint length = s.Length;
        for (uint i = 0; i < length; i++)
        {
            char c = s[i];
            if (c == separator)
            {
                parts.Append(part);
                part = "";
            }
            else
            {
                part = part + c;
            }
        }
        parts.Append(part);
        return parts;
    }

    string InsertChar(string s, uint index, char insert)
    {
        string result;
        uint length = s.Length;
        for (uint i = 0; i < length; i++)
        {
            if (i == index) { result = result + insert; }
            result = result + s[i];
        }
        if (index >= length) { result = result + insert; }
        return result;
    }

    string TrimLeft(string s)
    {
        uint length = s.Length;
        uint i = 0;
        while ((i < length) && Char.IsWhitespace(s[i])) { i++; }
        return s.Substring(i);
    }

    string TrimRight(string s)
    {
        uint length = s.Length;
        while ((length > 0) && Char.IsWhitespace(s[length - 1])) { length--; }
        return s.Substring(0, length);
    }

    string Trim(string s)
    {
        return TrimLeft(TrimRight(s));
    }

    // the original's in-place forms
    Substring(ref string s, uint start) { s = s.Substring(start); }
    Substring(ref string s, uint start, uint count) { s = s.Substring(start, count); }
    InsertChar(ref string s, uint index, char insert) { s = InsertChar(s, index, insert); }
    Replace(ref string s, string pattern, string replace) { s = Replace(s, pattern, replace); }
    Replace(ref string s, char pattern, char replace) { s = Replace(s, pattern, replace); }
    TrimLeft(ref string s) { s = TrimLeft(s); }
    TrimRight(ref string s) { s = TrimRight(s); }
    Trim(ref string s) { s = Trim(s); }
    ToUpper(ref string s) { s = ToUpper(s); }
    ToLower(ref string s) { s = ToLower(s); }

    string ToUpper(string s)
    {
        string result;
        uint length = s.Length;
        for (uint i = 0; i < length; i++)
        {
            result = result + Char.ToUpper(s[i]);
        }
        return result;
    }

    string ToLower(string s)
    {
        string result;
        uint length = s.Length;
        for (uint i = 0; i < length; i++)
        {
            result = result + Char.ToLower(s[i]);
        }
        return result;
    }

    int Compare(string left, string right)
    {
        uint i = 0;
        uint ll = left.Length;
        uint rl = right.Length;
        loop
        {
            if (i >= ll)
            {
                if (i >= rl) { return 0; }
                return -1;
            }
            if (i >= rl) { return 1; }
            if (left[i] != right[i])
            {
                if (left[i] < right[i]) { return -1; }
                return 1;
            }
            i++;
        }
        return 0;
    }

    string ToHexString(uint value, byte digits)
    {
        string result;
        for (byte i = digits; i > 0; i--)
        {
            uint nibble = (value >> ((i - 1) * 4)) & 0x0F;
            if (nibble < 10) { result = result + char(48 + nibble); }
            else { result = result + char(55 + nibble); }
        }
        return result;
    }

    string ToHexString(byte value, byte digits)
    {
        return ToHexString(uint(value), digits);
    }

    string ToHexString(long value, byte digits)
    {
        string result;
        for (byte i = digits; i > 0; i--)
        {
            long nibble = (value >> ((i - 1) * 4)) & 0x0F;
            uint n = uint(nibble);
            if (n < 10) { result = result + char(48 + n); }
            else { result = result + char(55 + n); }
        }
        return result;
    }

    byte GetByte(uint value, byte index)
    {
        if (index == 0) { return byte(value & 0xFF); }
        return byte(value >> 8);
    }

    byte GetByte(int value, byte index)
    {
        return GetByte(uint(value), index);
    }

    byte GetByte(long value, byte index)
    {
        long b = (value >> (index * 8)) & 0xFF;
        return byte(uint(b));
    }

    uint UIntFromBytes(byte b0, byte b1)
    {
        return uint(b0) + (uint(b1) << 8);
    }

    int IntFromBytes(byte b0, byte b1)
    {
        return int(UIntFromBytes(b0, b1));
    }

    long LongFromBytes(byte b0, byte b1, byte b2, byte b3)
    {
        return long(b0) + (long(b1) << 8) + (long(b2) << 16) + (long(b3) << 24);
    }

    // The original Screen's colours: the corpus prints in the console's own
    const uint Black = 0;
    const uint Red = 1;
    const uint Green = 2;
    const uint Blue = 3;
    const uint Yellow = 4;
    const uint White = 5;
    const uint Gray = 6;
    const uint Cyan = 7;
    const uint Magenta = 8;
}
