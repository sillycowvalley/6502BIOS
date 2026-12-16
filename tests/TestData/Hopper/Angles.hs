program Angles
{
    // Trig's members, for Hc2Tests (hc on the board against the IDE's compiler).
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/Trig"

    Hopper()
    {
        float a = 0.5;
        IO.WriteLn(Trig.Sin(a).ToString() + " " + Trig.Cos(a).ToString());
        IO.WriteLn(Trig.ATan2(1.0, -2.0).ToString());
    }
}
