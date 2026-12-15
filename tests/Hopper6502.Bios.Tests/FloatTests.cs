using System.Numerics;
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
            (float.NegativeInfinity, float.PositiveInfinity), (float.NegativeInfinity, float.NegativeInfinity), (0, float.NegativeInfinity),
            (float.PositiveInfinity, float.NaN), (float.NaN, float.NegativeInfinity), (-0.0f, 5), (5, -0.0f), (-5, -0.0f), (0, -5),
            (1e-40f, 1), (1, -1e-40f), (-1e-40f, 2), (1.5f, -1.75f), (-1.75f, 1.5f),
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
        // exponents 1 to 26 apart (Add's alignment, a byte at a time then a bit), either sign
        for (int i = 0; i < 160; i++)
        {
            float a = (float)((random.NextDouble() + 0.5) * Math.Pow(2, random.Next(-20, 20)));
            float b = (float)((random.NextDouble() + 0.5) * a * Math.Pow(2, -(1 + i % 26)));
            if (random.Next(2) == 0) b = -b;
            cases.Add(i % 2 == 0 ? (a, b) : (b, a));
        }
        // multipliers with zero low bytes (Mul skips them and makes them the multiplier), powers
        // of two (Mul copies the other mantissa) and mantissas 0x808000 and 0x800080 (not powers)
        cases.AddRange(new[] { (float.MaxValue, 2f), (2f, float.MaxValue), (1.2e-38f, 0.5f), (0.5f, 1.2e-38f),
            (-1.5e-38f, 0.25f), (3e38f, -4f), (1.00390625f, 1.00390625f), (1.0000152587890625f, -1.0000152587890625f) });
        // Mul's quarter squares: squares (x * x and x * -x), ties (odd mantissas whose product is
        // 25 bits wide: the bit below the result is the last one), products near the largest
        // and the smallest normal numbers, and powers of two whose products leave the range
        foreach (float x in new[] { 1.0f, 3.0f, 0.1f, 1.9999999f, 1.0000001f, 1.5f, 1e19f, 1.8446743e19f, 1.0842021e-19f, 1e-19f, 0.70710677f, 1.4142135f })
        {
            cases.Add((x, x));
            cases.Add((-x, x));
        }
        for (int i = 0; i < 40; i++)
        {
            float x = (float)((random.NextDouble() * 2 - 1) * Math.Pow(2, random.Next(-60, 60)));
            cases.Add((x, x));
        }
        for (int i = 0; i < 40; i++)
        {
            int m1 = random.Next(1 << 11, 1 << 13) | 1;
            long low = ((1L << 24) + m1 - 1) / m1, high = ((1L << 25) - 1) / m1;
            long m2 = random.NextInt64(low, high + 1) | 1;
            if (m1 * m2 < 1L << 24 || m1 * m2 >= 1L << 25) continue;
            float a = m1 * (float)Math.Pow(2, random.Next(-30, 10)), b = m2 * (float)Math.Pow(2, random.Next(-40, 0));
            cases.Add(i % 2 == 0 ? (a, b) : (-a, b));
        }
        cases.AddRange(new[] { (float.MaxValue / 1.5f, 1.5f), (float.MaxValue / 1.5f, 1.5000001f), (1.8446743e19f, 1.8446743e19f),
            (1.8446744e19f, 1.8446744e19f), (1.0842022e-19f, 1.0842022e-19f), (1.0842021e-19f, 1.0842021e-19f), (1.1754944e-38f, 1.0000001f),
            (2.3509887e-38f, 0.5f), (1e-20f, 1e-20f), (3e19f, 3e19f),
            (float.MaxValue, 1.0000001f), (1.17549435e-38f, 2.0f),
            (8.507059e37f, 4.0f), (8.507059e37f, 2.0f), (1.7014118e38f, 2.0f), (-1.1754944e-38f, 0.5f) });
        foreach (float c in new[] { 2.0f, 0.75f, 0.0234375f, 3f, -0.5f, 1.5f, 1.0f, 1.00390625f, 1.0000152587890625f, 1024f })
            for (int i = 0; i < 6; i++)
            {
                float x = (float)((random.NextDouble() * 2 - 1) * Math.Pow(2, random.Next(-30, 30)));
                cases.Add(i % 2 == 0 ? (x, c) : (c, x));
            }
        return cases;
    }

    /// <summary>The calls, with Mul by the quarter-square tables (or, with <paramref name="full"/>, the heap filled
    /// first: Mul has no room for them and shifts and adds), and AddTo, SubTo and MulTo into TOP.</summary>
    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public void FloatCallsMatchDotNet(bool full)
    {
        var cases = Cases();
        var m = new BiosMachine(boot: false);
        m.Disk.Write("systest", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        var data = new List<byte>();
        foreach (var (a, b) in cases)
        {
            data.AddRange(BitConverter.GetBytes(a));
            data.AddRange(BitConverter.GetBytes(b));
        }
        m.Disk.Write("FLOATS.DAT", data.ToArray(), false);
        m.Boot();
        string[] lines = m.Command(full ? "systest FLOAT F" : "systest FLOAT", 8_000_000_000).Split('\n', StringSplitOptions.RemoveEmptyEntries);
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
            if (!Same(f[6], a + b)) problems.Add($"addto {f[6]} expected {Bits(FlushToZero(a + b)):X8}");
            if (!Same(f[7], a - b)) problems.Add($"subto {f[7]} expected {Bits(FlushToZero(a - b)):X8}");
            if (!Same(f[8], a * b)) problems.Add($"multo {f[8]} expected {Bits(FlushToZero(a * b)):X8}");
            if (problems.Count > 0)
            {
                failures++;
                log.WriteLine($"{a:R} ({Bits(a):X8}), {b:R} ({Bits(b):X8}): " + string.Join(", ", problems));
            }
        }
        Assert.Equal(0, failures);
    }

    [Fact]
    public void FromLongMatchesDotNet()
    {
        var values = new List<int> { 0, 1, -1, 2, 3, 255, 256, -256, 16777215, 16777216, 16777217, 16777218, 16777219,
            33554431, 33554433, 33554435, 123456789, -123456789, int.MaxValue, int.MinValue, int.MinValue + 1, 0x7FFFFFC0, 0x7FFFFF7F };
        var random = new Random(1802);
        for (int i = 0; i < 200; i++) values.Add(unchecked((int)random.NextInt64(int.MinValue, 1L + int.MaxValue)) >> random.Next(0, 31));
        var m = new BiosMachine(boot: false);
        m.Disk.Write("systest", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.Disk.Write("FROMLONG.DAT", values.SelectMany(BitConverter.GetBytes).ToArray(), false);
        m.Boot();
        string[] lines = m.Command("systest FROMLONG", 2_000_000_000).Split('\n', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(values.Count, lines.Length);
        for (int i = 0; i < values.Count; i++)
        {
            string expected = Bits((float)values[i]).ToString("X8");
            Assert.True(expected == lines[i], $"{values[i]}: expected {expected}, got {lines[i]}");
        }
    }

    /// <summary>
    /// What Float.Print prints: the exact value of the float (denormals as zero), rounded to
    /// the given number of fraction digits (at most 9), halves away from zero.
    /// </summary>
    internal static string Printed(float f, int digits)
    {
        if (float.IsNaN(f)) return "nan";
        string sign = float.IsNegative(f) ? "-" : "";
        if (float.IsInfinity(f)) return sign + "inf";
        if (digits > 9) digits = 9;
        uint bits = Bits(f);
        int exponent = (int)(bits >> 23) & 0xFF;
        BigInteger mantissa = exponent == 0 ? 0 : (bits & 0x7FFFFF) | 0x800000;
        int e = exponent - 150;
        BigInteger scale = BigInteger.Pow(10, digits);
        BigInteger n;
        if (e >= 0) n = (mantissa << e) * scale;
        else
        {
            BigInteger divisor = BigInteger.One << -e;
            n = (mantissa * scale * 2 + divisor) / (divisor * 2);        // halves up
        }
        string text = n.ToString().PadLeft(digits + 1, '0');
        if (digits > 0) text = text[..^digits] + "." + text[^digits..];
        return sign + text;
    }

    [Fact]
    public void PrintMatchesDotNet()
    {
        var cases = new List<(float F, int Digits)>
        {
            (0, 6), (-0.0f, 6), (0, 0), (1, 6), (-1, 6), (1, 0), (0.5f, 0), (1.5f, 0), (2.5f, 0), (-2.5f, 0),
            (0.125f, 2), (0.375f, 2), (123.456f, 3), (123.456f, 6), (1e-7f, 6), (5e-7f, 6), (4.9e-7f, 6), (1e-7f, 9),
            (9.9999999f, 6), (9.99999f, 4), (99.5f, 0), (0.05f, 1), (3.14159265f, 9), (3.14159265f, 12),
            (float.MaxValue, 6), (-float.MaxValue, 0), (float.Epsilon, 6), (1e-38f, 9), (1.17549435e-38f, 9),
            (1e30f, 2), (16777216, 6), (16777217, 1), (8388608, 3), (8388607.5f, 0), (8388607.5f, 1),
            (2147483648f, 6), (-2147483648f, 0), (0.1f, 9), (0.2f, 9), (0.3f, 9), (1e9f, 9),
            (float.NaN, 6), (float.PositiveInfinity, 6), (float.NegativeInfinity, 2), (-1e-10f, 3),
        };
        var random = new Random(2026);
        for (int i = 0; i < 200; i++)
        {
            float f = (float)((random.NextDouble() * 2 - 1) * Math.Pow(2, random.Next(-40, 40)));
            cases.Add((f, random.Next(0, 11)));
        }
        var data = new List<byte>();
        foreach (var (f, digits) in cases) { data.AddRange(BitConverter.GetBytes(f)); data.Add((byte)digits); }
        var m = new BiosMachine(boot: false);
        m.Disk.Write("systest", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        m.Disk.Write("FPRINT.DAT", data.ToArray(), false);
        m.Boot();
        string[] lines = m.Command("systest FPRINT", 4_000_000_000).Split('\n', StringSplitOptions.RemoveEmptyEntries);
        Assert.Equal(cases.Count, lines.Length);
        for (int i = 0; i < 12; i++) log.WriteLine($"{cases[i].F:R} with {cases[i].Digits}: {lines[i]}");
        int failures = 0;
        for (int i = 0; i < cases.Count; i++)
        {
            var (f, digits) = cases[i];
            string expected = Printed(f, digits);
            if (expected != lines[i])
            {
                failures++;
                log.WriteLine($"{f:R} ({Bits(f):X8}), {digits} digits: expected {expected}, got {lines[i]}");
            }
        }
        // .NET's own formatting agrees where it is exact (a sample)
        Assert.Equal("123.456", Printed(123.456f, 3));
        Assert.Equal(((double)3.14159265f).ToString("F9", System.Globalization.CultureInfo.InvariantCulture), Printed(3.14159265f, 9));
        Assert.Equal(0, failures);
    }
}
