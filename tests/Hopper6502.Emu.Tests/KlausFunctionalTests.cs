using System.Globalization;
using System.Text.RegularExpressions;
using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Emu.Tests;

/// <summary>A fact that is skipped unless KLAUS_TESTS_DIR names a clone of Klaus Dormann's 6502_65C02_functional_tests.</summary>
public sealed class KlausFactAttribute : FactAttribute
{
    /// <summary>Sets Skip when the test binaries are not available.</summary>
    public KlausFactAttribute()
    {
        if (KlausFunctionalTests.BinDirectory == null)
        {
            Skip = "Set KLAUS_TESTS_DIR to a clone of github.com/Klaus2m5/6502_65C02_functional_tests";
        }
    }
}

/// <summary>
/// Runs Klaus Dormann's functional tests (not part of this repository: GPL). Each test loops on
/// a "jmp *" when it fails; the success trap address is read from the listing next to the binary.
/// </summary>
public class KlausFunctionalTests
{
    private readonly ITestOutputHelper output;

    /// <summary>Gets the output for reporting cycle counts.</summary>
    public KlausFunctionalTests(ITestOutputHelper output)
    {
        this.output = output;
    }

    /// <summary>The bin_files folder of the clone, or null when it is not available.</summary>
    public static string? BinDirectory
    {
        get
        {
            string? root = Environment.GetEnvironmentVariable("KLAUS_TESTS_DIR");
            if (string.IsNullOrEmpty(root)) return null;
            string bin = Path.Combine(root, "bin_files");
            return File.Exists(Path.Combine(bin, "6502_functional_test.bin")) ? bin : null;
        }
    }

    [KlausFact]
    public void FunctionalTestPasses() => RunTest("6502_functional_test", 0x3469);

    [KlausFact]
    public void ExtendedOpcodesTestPasses() => RunTest("65C02_extended_opcodes_test", 0x24F1);

    private void RunTest(string name, ushort defaultSuccess)
    {
        string bin = Path.Combine(BinDirectory!, name + ".bin");
        string lst = Path.Combine(BinDirectory!, name + ".lst");
        ushort success = File.Exists(lst) ? FindSuccessAddress(lst) ?? defaultSuccess : defaultSuccess;

        var bus = new FlatBus();
        File.ReadAllBytes(bin).CopyTo(bus.Memory, 0);
        var cpu = new Cpu65C02(bus) { PC = 0x0400 };

        const long limit = 200_000_000;
        while (cpu.Cycles < limit)
        {
            ushort before = cpu.PC;
            cpu.Step();
            if (cpu.PC == before) break; // trapped in "jmp *" or a branch to itself
        }
        output.WriteLine($"{name}: trapped at 0x{cpu.PC:X4} after {cpu.Cycles} cycles");
        Assert.True(cpu.PC == success,
            $"{name} trapped at 0x{cpu.PC:X4} (success is 0x{success:X4}) after {cpu.Cycles} cycles, last opcode 0x{cpu.LastOpcode:X2}");
    }

    private static ushort? FindSuccessAddress(string listingPath)
    {
        var pattern = new Regex(@"^([0-9a-fA-F]{4}) : 4c[0-9a-fA-F]{4}\s.*test passed, no errors");
        foreach (string line in File.ReadLines(listingPath))
        {
            Match match = pattern.Match(line);
            if (match.Success) return ushort.Parse(match.Groups[1].Value, NumberStyles.HexNumber);
        }
        return null;
    }
}
