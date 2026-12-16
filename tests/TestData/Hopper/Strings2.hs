program Strings2
{
    // Text's members (the second half), for Hc2Tests (hc on the board against the IDE's compiler).
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Text"

    Hopper()
    {
        string s = "  Hello, World  ";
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
