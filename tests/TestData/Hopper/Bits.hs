program Bits
{
    // long's & | ^ ~ << >> and strings' ordering, for Hc2Tests (hc on the board against the
    // IDE's compiler) and HopperTests (what the program prints on the board).
    uses "/Source/System/System"
    uses "/Source/System/IO"

    const long mask = long(0xFF) << 24;

    Hopper()
    {
        long a = 0x12345678;
        long b = a & 0xFFFF;
        b = b | (a ^ mask);
        b &= 0x0F0F0F0F;
        b |= 1;
        long c = ~a;
        c = c << 4;
        c = (c >> 8) + (a >> 31);
        int n = 3;
        long d = a << n;
        int i = 5;
        i &= int(b & 0x7FFF);
        IO.WriteLn(b.ToString() + " " + c.ToString() + " " + d.ToString() + " " + mask.ToString() + " " + i.ToString());
        string s = "apple";
        string t = "apricot";
        if (s < t) { IO.WriteLn("before"); }
        bool later = s >= t;
        if (!later) { IO.Write("!"); }
        IO.WriteLn((s > "app").ToString() + (s <= "apple").ToString() + ("b" > s).ToString() + ("" < s).ToString());
    }
}
