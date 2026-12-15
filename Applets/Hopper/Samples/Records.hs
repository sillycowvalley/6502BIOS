program Records
{
    // Records and lists are values: assigning one copies it
    uses "/Source/System/System"
    uses "/Source/System/IO"

    record Point { int x; int y; }
    record Shape { string name; <Point> corners; }

    Shape Square(int size)
    {
        Shape s;
        s.name = "square";
        Point p;
        s.corners.Append(p);
        p.x = size;
        s.corners.Append(p);
        p.y = size;
        s.corners.Append(p);
        p.x = 0;
        s.corners.Append(p);
        return s;
    }

    Show(Shape s)
    {
        IO.Write(s.name + ":");
        foreach (var c in s.corners)
        {
            IO.Write(" (" + c.x.ToString() + "," + c.y.ToString() + ")");
        }
        IO.WriteLn("");
    }

    Hopper()
    {
        Shape a = Square(2);
        Shape b = a;
        b.name = "moved";
        for (uint i = 0; i < b.corners.Count; i++)
        {
            b.corners[i].x += 10;
        }
        Show(a);
        Show(b);
        <string> names;
        names.Append(a.name);
        names.Append(b.name);
        IO.WriteLn(names.Count.ToString() + " shapes");
    }
}
