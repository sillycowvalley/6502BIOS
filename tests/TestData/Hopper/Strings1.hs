program Strings1
{
    // Text's members (the first half), for Hc2Tests (hc on the board against the IDE's compiler).
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Text"

    Hopper()
    {
        string s = "  Hello, World  ";
        IO.WriteLn(Text.Trim(s) + "|" + Text.TrimLeft(s) + "|" + Text.TrimRight(s));
        IO.WriteLn(Text.ToUpper(s) + Text.ToLower(s));
        IO.WriteLn(Text.Replace(s, 'o', '0') + Text.Replace(s, "World", "there"));
    }
}
