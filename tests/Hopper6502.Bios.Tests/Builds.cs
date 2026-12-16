using System.Collections.Concurrent;
using Hopper6502.Asm;

namespace Hopper6502.Bios.Tests;

/// <summary>Assembles the BIOS and applets once per test run.</summary>
public static class Builds
{
    private static readonly ConcurrentDictionary<string, Lazy<AssemblyResult>> cache = new();

    /// <summary>The BIOS (BIOS/BIOS.asm) built for the v2 board at a clock (CPU_14MHZ, CPU_10MHZ at 10 MHz, or CPU_8MHZ at bring-up).</summary>
    public static AssemblyResult Bios(long clockHz = HopperSbcV2.FastClockHz) =>
        Get(TestPaths.Repo("BIOS/BIOS.asm"), AssemblerOptions.HopperSbcDefinesFor(2, clockHz));

    /// <summary>The v3 board's BIOS (BIOS/V3/BIOS.asm, 3.3 V, HOPPER_V3).</summary>
    public static AssemblyResult BiosV3 =>
        Get(TestPaths.Repo("BIOS/V3/BIOS.asm"), AssemblerOptions.HopperSbcDefinesFor(3));

    /// <summary>An applet under Applets/ (the living copies, built against Interface/).</summary>
    public static AssemblyResult Applet(string relative) => Get(TestPaths.Repo(Path.Combine("Applets", relative)));

    /// <summary>A benchmark under Benchmarks/ (the regular benchmarks, built as applets).</summary>
    public static AssemblyResult Benchmark(string relative) => Get(TestPaths.Repo(Path.Combine("Benchmarks", relative)));

    /// <summary>A program built without the optimiser (AssemblerOptions.Optimise = false).</summary>
    public static AssemblyResult Plain(string repoRelative) => Get(TestPaths.Repo(repoRelative), null, optimise: false);

    /// <summary>A program built with only the optimisations the board's own assembler makes (AssemblerOptions.AsTheBoard): what asm writes, byte for byte.</summary>
    public static AssemblyResult Board(string repoRelative) => Get(TestPaths.Repo(repoRelative), null, board: true);

    internal static AssemblyResult Get(string path, string[]? defines = null, bool optimise = true, bool board = false)
    {
        string key = (defines == null ? path : path + "|" + string.Join(",", defines)) + (optimise ? "" : "|plain") + (board ? "|board" : "");
        var result = cache.GetOrAdd(key, _ => new Lazy<AssemblyResult>(() =>
        {
            var options = defines == null ? new AssemblerOptions() : new AssemblerOptions { Defines = new(defines) };
            options.Optimise = optimise;
            options.AsTheBoard = board;
            return Assembler.Assemble(path, options);
        })).Value;
        if (!result.Success)
            throw new InvalidOperationException($"{path} does not assemble:\n" + string.Join("\n", result.Messages.Take(20)));
        return result;
    }
}
