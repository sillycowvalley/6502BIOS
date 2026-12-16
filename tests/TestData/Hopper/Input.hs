program Input
{
    // The library's input members, for Hc2Tests (hc on the board against the IDE's compiler):
    // IO.ReadLn and the TryParse members.
    uses "/Source/System/System"
    uses "/Source/System/IO"

    Hopper()
    {
        IO.Write("a number: ");
        string line = IO.ReadLn();
        int i;
        uint u;
        byte b;
        if (Int.TryParse(line, ref i))
        {
            IO.WriteLn("int " + i.ToString());
        }
        if (UInt.TryParse(line, ref u))
        {
            IO.WriteLn("uint " + u.ToString());
        }
        if (Byte.TryParse(line, ref b))
        {
            IO.WriteLn("byte " + b.ToString());
        }
    }
}
