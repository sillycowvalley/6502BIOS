using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.Integration.Tests;

/// <summary>
/// Measures the emulated cycles (8 MHz) that real work takes on a board running a given BIOS:
/// each step is timed from typing the command to the next prompt, printed, and checked against
/// an upper bound. The numbers include waiting for serial input and the EEPROM, as on the board.
/// </summary>
public sealed class BenchmarkRunner
{
    private readonly ITestOutputHelper output;

    public BenchmarkRunner(string biosPath, ITestOutputHelper output)
    {
        this.output = output;
        Board = new Board(biosPath);
        output.WriteLine($"BIOS {biosPath}: {Board.Bios.Size} bytes");
    }

    public Board Board { get; }

    /// <summary>The measurements so far: step name and cycles.</summary>
    public List<(string Step, long Cycles)> Results { get; } = new();

    /// <summary>Runs a step, prints its cycles and fails if they exceed <paramref name="limit"/>.</summary>
    public string Measure(string step, long limit, Func<string> action)
    {
        long start = Board.Sbc.Cycles;
        string text = action();
        long cycles = Board.LastOutputCycle - start; // to the last character of the reply (the prompt)
        Results.Add((step, cycles));
        output.WriteLine($"{step,-24} {cycles,14:N0} cycles  {cycles / 8000.0,10:N1} ms  (limit {limit:N0})");
        Assert.True(cycles <= limit, $"{step} took {cycles:N0} cycles, more than {limit:N0}");
        return text;
    }

    /// <summary>Builds an applet from Applets/ and saves it as NAME.COM, measured.</summary>
    public AssemblyResult Install(string relative, string name, long limit)
    {
        AssemblyResult applet = Board.AssembleFromRoot(Path.Combine("Applets", relative));
        Measure($"HEX {name} ({applet.Size} B)", limit, () => Board.UploadHex(name, applet));
        return applet;
    }

    /// <summary>Copies a file from Applets/ to the EEPROM with RECEIVE, measured.</summary>
    public void Copy(string relative, string boardName, long limit)
    {
        byte[] bytes = File.ReadAllBytes(Path.Combine(Board.Root, "Applets", relative));
        Measure($"RECEIVE {boardName}", limit, () => Board.CopyFile(boardName, bytes));
    }

    /// <summary>Runs a command to the next prompt, measured, and checks it printed <paramref name="expected"/>.</summary>
    public string Run(string command, string expected, long limit)
    {
        string text = Measure(command, limit, () => Board.Run(command, limit + Board.DefaultBudget));
        Assert.Contains(expected, text);
        return text;
    }
}
