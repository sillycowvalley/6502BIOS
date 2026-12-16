program Hello
{
    // The smallest Hopper program: build it in the IDE (F7), run it on the board with hvm hello
    uses "/Source/System/System"
    uses "/Source/System/IO"

    Hopper()
    {
        IO.WriteLn("Hello, World!");
    }
}
