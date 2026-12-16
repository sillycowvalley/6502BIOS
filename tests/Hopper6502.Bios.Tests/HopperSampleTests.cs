using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The Hopper samples (Applets/Hopper/Samples, which Install /usr puts in /usr/src/hopper), compiled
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

    [Fact]
    public void EverySampleIsTested()
    {
        var names = Directory.GetFiles(TestPaths.Repo("Applets/Hopper/Samples"), "*.hs").Select(Path.GetFileNameWithoutExtension).OrderBy(n => n);
        Assert.Equal(Samples().Select(s => (string)s[0]).OrderBy(n => n), names);
    }
}
