using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The float calls against .NET single precision (round to nearest even), with the BIOS's
/// flush to zero: denormal results become zero.
/// </summary>
public class FloatTests
{
    private readonly ITestOutputHelper log;

    public FloatTests(ITestOutputHelper log) { this.log = log; }

    private static uint Bits(float f) => BitConverter.SingleToUInt32Bits(f);
    private static float Float(uint bits) => BitConverter.UInt32BitsToSingle(bits);

    private static float FlushToZero(float f) =>
        float.IsSubnormal(f) ? (float.IsNegative(f) ? -0.0f : 0.0f) : f;

    // results compare as bit patterns, except that any NaN matches any NaN
    private static bool Same(string actual, float expected)
    {
        uint bits = uint.Parse(actual, System.Globalization.NumberStyles.HexNumber);
        if (float.IsNaN(expected)) return float.IsNaN(Float(bits));
        return bits == Bits(FlushToZero(expected));
    }

    internal static List<(float A, float B)> Cases()
    {
        var cases = new List<(float, float)>
        {
            (1, 2), (1.5f, -0.25f), (-3, -3), (3, 3), (0, 0), (-0.0f, 0), (0, -0.0f), (-0.0f, -0.0f),
            (1, 0), (-1, 0), (0, 5), (float.PositiveInfinity, 1), (float.PositiveInfinity, float.PositiveInfinity),
            (float.PositiveInfinity, float.NegativeInfinity), (float.NegativeInfinity, 0), (float.NaN, 1), (2, float.NaN),
            (1, float.PositiveInfinity), (float.MaxValue, float.MaxValue), (float.MaxValue, 0.5f),
            (1e-30f, 1e-30f), (1e-30f, 1e30f), (1, 1e-8f), (1, 5.9604645e-8f), (1, 5.9604648e-8f),
            (16777216, 1), (16777217, 1), (0.1f, 0.2f), (123456.789f, 0.001f), (-2147483520f, 1), (2147483520f, 1),
            (2147483648f, 1), (-2147483648f, 1), (-0.99f, 1), (12345678.9f, -98765.4f), (3.14159265f, 2.71828183f),
            (1.0000001f, 0.9999999f), (8388607.5f, 0.5f), (7, 3), (-7, 3), (1e10f, 3),
        };
        var random = new Random(6502);
        for (int i = 0; i < 300; i++)
        {
            // normal numbers with exponents well inside the range (no denormal boundary cases)
            float Next() => (float)((random.NextDouble() * 2 - 1) * Math.Pow(2, random.Next(-60, 60)));
            float a = Next(), b = Next();
            if (i % 5 == 0) b = a * (1 + (float)random.NextDouble() * 1e-6f);   // close values
            cases.Add((a, b));
        }
        return cases;
    }

    [Fact]
    public void FloatCallsMatchDotNet()
    {
        var cases = Cases();
        var m = new BiosMachineV2(boot: false);
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        var data = new List<byte>();
        foreach (var (a, b) in cases)
        {
            data.AddRange(BitConverter.GetBytes(a));
            data.AddRange(BitConverter.GetBytes(b));
        }
        m.Disk.Write("FLOATS.DAT", data.ToArray(), false);
        m.Boot();
        string[] lines = m.Command("SYSTEST FLOAT", 4_000_000_000).Split('\n', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(cases.Count, lines.Length);
        for (int i = 0; i < 4; i++) log.WriteLine($"{cases[i].A} {cases[i].B}: {lines[i]}");
        int failures = 0;
        for (int i = 0; i < cases.Count; i++)
        {
            var (a, b) = cases[i];
            string[] f = lines[i].Split(' ');
            var problems = new List<string>();
            if (!Same(f[0], a + b)) problems.Add($"add {f[0]} expected {Bits(FlushToZero(a + b)):X8}");
            if (!Same(f[1], a - b)) problems.Add($"sub {f[1]} expected {Bits(FlushToZero(a - b)):X8}");
            if (!Same(f[2], a * b)) problems.Add($"mul {f[2]} expected {Bits(FlushToZero(a * b)):X8}");
            if (!Same(f[3], a / b)) problems.Add($"div {f[3]} expected {Bits(FlushToZero(a / b)):X8}");
            double t = Math.Truncate((double)a);
            string toLong = float.IsNaN(a) || t >= 2147483648.0 || t < -2147483648.0
                ? "--------" : ((uint)(int)t).ToString("X8");
            if (f[4] != toLong) problems.Add($"tolong {f[4]} expected {toLong}");
            // LT EQ (the calls), NE GE LE GT (System/Float), then LT again after GT (GT keeps NEXT and TOP)
            static string B(bool x) => x ? "1" : "0";
            string flags = B(a < b) + B(a == b) + B(a != b) + B(a >= b) + B(a <= b) + B(a > b) + B(a < b);
            if (f[5] != flags) problems.Add($"lt/eq/ne/ge/le/gt/lt {f[5]} expected {flags}");
            if (problems.Count > 0)
            {
                failures++;
                log.WriteLine($"{a:R} ({Bits(a):X8}), {b:R} ({Bits(b):X8}): " + string.Join(", ", problems));
            }
        }
        Assert.Equal(0, failures);
    }
}
