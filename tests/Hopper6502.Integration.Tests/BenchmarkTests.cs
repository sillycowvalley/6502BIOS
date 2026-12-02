using Xunit.Abstractions;

namespace Hopper6502.Integration.Tests;

/// <summary>
/// Cycle benchmarks of real work on the emulated board. They print their numbers (Test Explorer:
/// the test's output) and fail only if a step takes far longer than it does today. To measure
/// another BIOS, pass its path to <see cref="BenchmarkRunner"/>.
/// </summary>
public class BenchmarkTests
{
    private readonly ITestOutputHelper output;

    public BenchmarkTests(ITestOutputHelper output) { this.output = output; }

    private const long Second = 8_000_000; // emulated cycles in one second at 8 MHz

    /// <summary>The new BIOS (BIOS/BIOS.asm).</summary>
    public const string NewBios = "BIOS/BIOS.asm";

    [Theory]
    [InlineData(Board.OriginalBios)]
    [InlineData(NewBios)]
    public void ShellCommandsAndUploads(string bios)
    {
        var bench = new BenchmarkRunner(bios, output);
        var board = bench.Board;
        bench.Measure("boot to prompt", Second / 4, () => { board.Boot(); return board.Output; });
        bench.Measure("FORMAT", 2 * Second, () => { board.Format(); return ""; });
        bench.Install("VM/vasm.asm", "VASM", 30 * Second);
        bench.Install("Tools/receive.asm", "RECEIVE", 5 * Second);
        bench.Run("DIR", "VASM.COM", Second / 2);
        bench.Run("MEM", "BYTES", Second / 2);           // old: BYTES AVAILABLE, new: BYTES FREE
    }

    [Theory]
    [InlineData(Board.OriginalBios)]
    [InlineData(NewBios)]
    public void VasmAssemblesAndVmRunsNoel(string bios)
    {
        var bench = new BenchmarkRunner(bios, output);
        var board = bench.Board;
        board.Boot();
        board.Format();
        bench.Install("VM/vasm.asm", "VASM", 30 * Second);
        bench.Install("VM/VM.asm", "VM", 30 * Second);
        bench.Install("Tools/receive.asm", "RECEIVE", 5 * Second);
        bench.Copy("VM/Samples/noel.vma", "NOEL.VMA", 20 * Second);
        bench.Run("VASM NOEL", "Created", 20 * Second);
        bench.Run("VM NOEL", "500500", 20 * Second);
    }

    [Theory]
    [InlineData(Board.OriginalBios)]
    [InlineData(NewBios)]
    public void CCompilesAndRunsHello(string bios)
    {
        var bench = new BenchmarkRunner(bios, output);
        var board = bench.Board;
        board.Boot();
        board.Format();
        bench.Install("C/CC.asm", "CC", 120 * Second);
        bench.Install("Tools/receive.asm", "RECEIVE", 5 * Second);
        bench.Copy("C/Samples/hello.c", "HELLO.C", 20 * Second);
        bench.Run("CC HELLO", "Saved", 60 * Second);
        bench.Run("HELLO", "Hello World!", 2 * Second);
    }
}
