using System.Collections.Concurrent;
using Hopper6502.Asm;

namespace Hopper6502.Bios.Tests;

/// <summary>Assembles the BIOS and applets once per test run.</summary>
public static class Builds
{
    private static readonly ConcurrentDictionary<string, Lazy<AssemblyResult>> cache = new();

    /// <summary>The new BIOS (BIOS/BIOS.asm).</summary>
    public static AssemblyResult Bios => Get(TestPaths.Repo("BIOS/BIOS.asm"));

    /// <summary>The new BIOS built for the v2 board at a clock (CPU_14MHZ, or CPU_8MHZ at bring-up).</summary>
    public static AssemblyResult BiosV2(long clockHz = 14_000_000) =>
        Get(TestPaths.Repo("BIOS/BIOS.asm"), AssemblerOptions.HopperSbcDefinesFor(2, clockHz));

    /// <summary>The new BIOS built for the v3 board (3.3 V, HOPPER_V3).</summary>
    public static AssemblyResult BiosV3 =>
        Get(TestPaths.Repo("BIOS/BIOS.asm"), AssemblerOptions.HopperSbcDefinesFor(3));

    /// <summary>An applet under Applets/ (the living copies, built against Interface/).</summary>
    public static AssemblyResult Applet(string relative) => Get(TestPaths.Repo(Path.Combine("Applets", relative)));

    /// <summary>A benchmark under Benchmarks/ (the regular benchmarks, built as applets).</summary>
    public static AssemblyResult Benchmark(string relative) => Get(TestPaths.Repo(Path.Combine("Benchmarks", relative)));

    private static AssemblyResult Get(string path, string[]? defines = null)
    {
        string key = defines == null ? path : path + "|" + string.Join(",", defines);
        var result = cache.GetOrAdd(key, _ => new Lazy<AssemblyResult>(() =>
            Assembler.Assemble(path, defines == null ? null : new AssemblerOptions { Defines = new(defines) }))).Value;
        if (!result.Success)
            throw new InvalidOperationException($"{path} does not assemble:\n" + string.Join("\n", result.Messages.Take(20)));
        return result;
    }
}
