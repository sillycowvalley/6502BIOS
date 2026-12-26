using System.Text;
using IntShared;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The sessions of int that the 6502, Reggie and the Altoid-86 share (tests/TestData/int_shared,
/// whose README has the format), played on this board's int in both its builds. TTLSim holds the
/// same folder, Ida/Samples/int_shared, and plays it on Ken's int: a change is made in both.
/// </summary>
public sealed class IntSharedTests(ITestOutputHelper log)
{
    private static string Folder => TestPaths.Repo("tests/TestData/int_shared");

    public static IEnumerable<object[]> Sessions() =>
        from program in new[] { "Int/int.asm", "Int/int6502.asm" }
        from file in Directory.EnumerateFiles(Folder, "*.txt").Order(StringComparer.Ordinal)
        select new object[] { program, Path.GetFileNameWithoutExtension(file) };

    [Theory]
    [MemberData(nameof(Sessions))]
    public void SessionReadsAsItSays(string program, string name)
    {
        var session = IntSession.Parse(name, File.ReadAllText(Path.Combine(Folder, name + ".txt")));
        var board = new Board(program, session);
        string? differs = session.Play(IntSession.Hopper6502, board);
        log.WriteLine(board.Output);
        Assert.True(differs is null, differs);
    }

    private sealed class Board : IIntBoard
    {
        private readonly BiosMachine machine = new BiosMachine(boot: false).WithCommands();
        private long end;

        public Board(string program, IntSession session)
        {
            machine.Disk.Write("bin/int", Builds.Applet(program).Image, true);
            foreach ((string name, string text) in session.Files) machine.Disk.Write(name, Encoding.ASCII.GetBytes(text), false);
            machine.Boot();
        }

        public string Output => machine.Output;

        public bool Run()
        {
            machine.Run(20_000);
            return machine.Cycles < end;
        }

        public void Type(string keys)
        {
            end = machine.Cycles + 300_000_000;
            machine.Type(keys);
        }
    }
}
