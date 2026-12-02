using System.Collections.Concurrent;
using Hopper6502.Asm;

namespace Hopper6502.Bios.Tests;

/// <summary>Assembles the BIOS and applets once per test run.</summary>
public static class Builds
{
    private static readonly ConcurrentDictionary<string, Lazy<AssemblyResult>> cache = new();

    /// <summary>The new BIOS (BIOS/BIOS.asm).</summary>
    public static AssemblyResult Bios => Get(TestPaths.Repo("BIOS/BIOS.asm"));

    /// <summary>An applet under Applets/ (the living copies, built against Interface/).</summary>
    public static AssemblyResult Applet(string relative) => Get(TestPaths.Repo(Path.Combine("Applets", relative)));

    private static AssemblyResult Get(string path)
    {
        var result = cache.GetOrAdd(path, p => new Lazy<AssemblyResult>(() => Assembler.Assemble(p))).Value;
        if (!result.Success)
            throw new InvalidOperationException($"{path} does not assemble:\n" + string.Join("\n", result.Messages.Take(20)));
        return result;
    }
}
