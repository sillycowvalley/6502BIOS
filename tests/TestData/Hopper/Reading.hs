program Reading
{
    // The library's input members, for Hc2Tests (hc on the board against the IDE's compiler):
    // Input: ReadLn and the TryParse members; FloatInput's TryParseFloat.
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Input"
    uses "/Source/System/FloatInput"

    Hopper()
    {
        IO.Write("a number: ");
        string line = Input.ReadLn();
        int i;
        uint u;
        byte b;
        long l;
        float f;
        if (Input.TryParseInt(line, ref i))
        {
            IO.WriteLn("int " + i.ToString());
        }
        if (Input.TryParseUInt(line, ref u))
        {
            IO.WriteLn("uint " + u.ToString());
        }
        if (Input.TryParseByte(line, ref b))
        {
            IO.WriteLn("byte " + b.ToString());
        }
        if (Input.TryParseLong(line, ref l))
        {
            IO.WriteLn("long " + l.ToString());
        }
        if (FloatInput.TryParseFloat(line, ref f))
        {
            IO.WriteLn("float " + f.ToString());
        }
    }
}
