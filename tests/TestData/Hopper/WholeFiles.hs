program WholeFiles
{
    // FileText's members, for Hc2Tests (hc on the board against the IDE's compiler).
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/FileText"

    Hopper()
    {
        if (FileText.WriteAllText("a.txt", "one\ntwo"))
        {
            IO.WriteLn(FileText.ReadAllText("a.txt"));
            <string> lines = FileText.ReadAllLines("a.txt");
            if (FileText.WriteAllLines("b.txt", lines))
            {
                IO.WriteLn(lines.Count.ToString());
            }
        }
    }
}
