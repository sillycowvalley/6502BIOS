using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The Hopper samples (Applets/Hopper/Samples), compiled
/// by the IDE's compiler and run by hvm on the emulated board, with what each must print.
/// </summary>
public class HopperSampleTests
{
    private readonly ITestOutputHelper log;

    public HopperSampleTests(ITestOutputHelper log) { this.log = log; }

    public static IEnumerable<object[]> Samples() => new[]
    {
        new object[] { "Hello", "Hello, World!\n" },
        new object[] { "Records", "square: (0,0) (2,0) (2,2) (0,2)\nmoved: (10,0) (12,0) (12,2) (10,2)\n2 shapes\n" },
        new object[] { "Delegates", "sum 15\ndifference -13\nproduct 120\n" },
        new object[] { "Files", "lines.txt: 21 bytes\n1: line 1\n2: line 2\n3: line 3\ndeleted: true\n" },
    };

    [Theory]
    [MemberData(nameof(Samples))]
    public void EachSampleRunsOnTheBoard(string name, string expected)
    {
        var result = HopperCompiler.Compile(TestPaths.Repo($"Applets/Hopper/Samples/{name}.hs"),
            new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Equal(expected, HvmTests.RunProgram(log, result.Program!, name.ToLowerInvariant()));
    }

    /// <summary>
    /// Tetris (Samples/Tetris, TTLSim's, on the serial console through Screen and Keyboard) driven
    /// by scripted keys for about 300 frames: it draws its well, moves, turns and drops pieces,
    /// and q ends it with its score, the screen given back and no fault.
    /// </summary>
    [Fact]
    public void TetrisPlaysAndEnds()
    {
        var result = HopperCompiler.Compile(TestPaths.Repo("Applets/Hopper/Samples/Tetris/tetris.hs"),
            new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("tetris", result.Program!.ToBytes(), (byte)0x20);
        m.Boot();
        m.Mark();
        m.Type("hvm tetris -l 9\r");                            // level 9: the pieces fall fast enough to stack in the test
        string[] keys = { "\u001b[D", "\u001b[D", " ", "\u001b[B", "\u001b[C", "\u001b[A", "\u001b[B", "\u001b[B" };
        for (int frame = 0; frame < 300; frame++)
        {
            m.Run(300_000);                                        // about 20 ms at 14.7456 MHz
            if (frame % 12 == 11) m.Type(keys[frame / 12 % keys.Length]);
        }
        m.Type("q");
        string text = m.WaitFor(m.Prompt, 200_000_000);
        log.WriteLine(text.Replace("\u001b", "ESC"));
        Assert.Contains("\u001b[?25l", text);                     // the cursor hidden while it plays
        Assert.Matches(@"\u001b\[\?25hscore \d+ lines \d+\r?\n", text);  // given back, and the score
        Assert.DoesNotContain("fault", text);
        int pieces = System.Text.RegularExpressions.Regex.Matches(text, @"\u001b\[14;66H").Count;   // the score panel, painted for each new piece
        log.WriteLine($"{text.Length:N0} characters, {pieces} pieces");
        Assert.True(pieces >= 3, $"{pieces} pieces: the pieces did not fall and come");
    }

    [Fact]
    public void EverySampleIsTested()
    {
        var names = Directory.GetFiles(TestPaths.Repo("Applets/Hopper/Samples"), "*.hs").Select(Path.GetFileNameWithoutExtension).OrderBy(n => n);
        Assert.Equal(Samples().Select(s => (string)s[0]).OrderBy(n => n), names);
    }
}
