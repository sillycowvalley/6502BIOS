program Files
{
    // Writes a file, reads it back a line at a time, and deletes it
    uses "/Source/System/System"
    uses "/Source/System/IO"
    uses "/Source/System/File"

    Hopper()
    {
        file f = File.Create("lines.txt");
        for (uint i = 1; i <= 3; i++)
        {
            f.Append("line " + i.ToString());
            f.Append(byte(10));
        }
        f.Flush();
        IO.WriteLn("lines.txt: " + File.GetSize("lines.txt").ToString() + " bytes");
        file g = File.Open("lines.txt");
        uint count = 0;
        loop
        {
            string line = g.ReadLine();
            if (!g.IsValid()) { break; }
            count++;
            IO.WriteLn(count.ToString() + ": " + line);
        }
        File.Delete("lines.txt");
        IO.WriteLn("deleted: " + (!File.Exists("lines.txt")).ToString());
    }
}
