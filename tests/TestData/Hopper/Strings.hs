program Strings
{
    // String's members, for Hc2Tests (hc on the board against the IDE's compiler).
    uses "/Source/System/System"
    uses "/Source/System/IO"

    Hopper()
    {
        string s = "  Hello, World  ";
        uint index;
        IO.WriteLn(s.Trim() + "|" + s.TrimLeft() + "|" + s.TrimRight());
        IO.WriteLn(s.ToUpper() + s.ToLower());
        IO.WriteLn(s.Replace('o', '0') + s.Replace("World", "there"));
        if (s.StartsWith("  He") && s.EndsWith(' ') && s.EndsWith("d  "))
        {
            IO.WriteLn("ends");
        }
        if (s.Contains('W') && s.Contains("lo,") && s.IndexOf('o', ref index) && s.IndexOf("World", ref index))
        {
            IO.WriteLn(index.ToString());
        }
        if (s.IndexOf('o', 7, ref index))
        {
            IO.WriteLn(index.ToString() + " " + String.Compare(s, "  Hello").ToString());
        }
    }
}
