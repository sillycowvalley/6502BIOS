program AllText
{
    // Every one of Text's members at once, for Hc2Tests: more than hc3 held when it read the whole
    // .hst (it reads each method's trees from the file as it compiles it).
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Text"

    Hopper()
    {
        string s = "  Hello, World  ";
        IO.WriteLn(Text.Trim(s) + "|" + Text.TrimLeft(s) + "|" + Text.TrimRight(s));
        IO.WriteLn(Text.ToUpper(s) + Text.ToLower(s));
        IO.WriteLn(Text.Replace(s, 'o', '0') + Text.Replace(s, "World", "there"));
        uint index;
        if (Text.StartsWith(s, "  He") && Text.EndsWith(s, ' ') && Text.EndsWith(s, "d  "))
        {
            IO.WriteLn("ends");
        }
        if (Text.Contains(s, 'W') && Text.Contains(s, "lo,") && Text.IndexOf(s, 'o', ref index) && Text.IndexOf(s, "World", ref index))
        {
            IO.WriteLn(index.ToString());
        }
        if (Text.IndexOf(s, 'o', 7, ref index))
        {
            IO.WriteLn(index.ToString() + " " + Text.Compare(s, "  Hello").ToString());
        }
    }
}
