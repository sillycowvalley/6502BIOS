using Hopper6502.Asm;
using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The C runtime's divide and remainder (Applets/C/Runtime/CMath.asm, which pas's programs also call) against
/// tests/TestData/CMath/CMathReference.asm, the routines as they were before divide() and divide32() took
/// only the passes a quotient bit can need. Both are called on the emulated CPU with the same operands
/// (edge cases, every divisor under 600, and a large random set), and their quotients and remainders must
/// be the same, division by zero included; for a divisor that is not zero they must also be C's (truncated
/// toward zero, the remainder with the dividend's sign), and Mul32's products C's. The cycles of each are reported.
/// </summary>
public class CMathDivideTests
{
    private const ushort Stub = 0x0200;      // JSR method, then the address the run stops at
    private const int Top = 0x12;            // ZP.TOP0-3
    private const int Next = 0x16;           // ZP.NEXT0-3

    private readonly ITestOutputHelper log;

    public CMathDivideTests(ITestOutputHelper log) { this.log = log; }

    private sealed class Ram : IBus
    {
        public byte[] Memory { get; } = new byte[0x10000];
        public byte Read(ushort address) => Memory[address];
        public void Write(ushort address, byte value) => Memory[address] = value;
    }

    /// <summary>A build of CMath on a CPU of its own, its methods called directly.</summary>
    private sealed class Runtime
    {
        private readonly Ram ram = new();
        private readonly Cpu65C02 cpu;
        private readonly AssemblyResult build;

        public Runtime(string harness)
        {
            // as the board's asm builds a program, which copies no method into another
            build = Builds.Get(TestPaths.Repo(Path.Combine("tests", "TestData", "CMath", harness)), null, board: true);
            build.Memory.CopyTo(ram.Memory, 0);
            cpu = new Cpu65C02(ram);
        }

        public long Cycles { get; private set; }

        /// <summary>NEXT = a, TOP = b, then the method (Div16, Mod16, Div32, Mod32); returns TOP (bytes bytes of it).</summary>
        public uint Call(string method, uint a, uint b, int bytes)
        {
            // the long routines are CMath32.Mul, Div and Mod (the reference has them in CMath as Mul32 ...)
            int target = build.Symbols.TryGetValue("CMath." + method, out int t) ? t : build.Symbols["CMath32." + method.Replace("32", "")];
            ram.Memory[Stub] = 0x20;
            ram.Memory[Stub + 1] = (byte)target;
            ram.Memory[Stub + 2] = (byte)(target >> 8);
            for (int i = 0; i < 4; i++)
            {
                ram.Memory[Next + i] = i < bytes ? (byte)(a >> (8 * i)) : (byte)0;
                ram.Memory[Top + i] = i < bytes ? (byte)(b >> (8 * i)) : (byte)0;
            }
            cpu.SP = 0xFF;
            cpu.PC = Stub;
            long start = cpu.Cycles;
            int steps = 0;
            while (cpu.PC != Stub + 3)
            {
                cpu.Step();
                if (++steps > 100_000) throw new InvalidOperationException($"CMath.{method}({a}, {b}) does not return");
            }
            Cycles += cpu.Cycles - start;
            uint result = 0;
            for (int i = 0; i < bytes; i++) result |= (uint)ram.Memory[Top + i] << (8 * i);
            return result;
        }
    }

    private static IEnumerable<(ushort A, ushort B)> Cases16()
    {
        ushort[] edges = { 0, 1, 2, 3, 7, 10, 50, 100, 127, 128, 129, 254, 255, 256, 257, 511, 512, 1000, 4096,
            0x00FF, 0x0100, 0x7FFE, 0x7FFF, 0x8000, 0x8001, 0xFF00, 0xFF01, 0xFF7F, 0xFF80, 0xFFFE, 0xFFFF };
        foreach (ushort a in edges)
            foreach (ushort b in edges)
                yield return (a, b);
        var random = new Random(16);
        ushort Any() => (ushort)(random.Next(0x10000) >> random.Next(16));   // every size
        for (int b = 0; b < 600; b++)
            for (int i = 0; i < 24; i++)
            {
                yield return ((ushort)Any(), (ushort)b);
                yield return ((ushort)Any(), (ushort)-b);
            }
        for (int i = 0; i < 60_000; i++)
            yield return (Any(), Any());
    }

    private static IEnumerable<(uint A, uint B)> Cases32()
    {
        uint[] edges = { 0, 1, 2, 3, 10, 50, 100, 127, 128, 255, 256, 257, 32767, 32768, 65535, 65536, 65537,
            0x00FFFFFF, 0x01000000, 0x7FFFFFFF, 0x80000000, 0x80000001, 0xFFFFFF00, 0xFFFF0000, 0xFF000000,
            0xFFFFFF80, 0xFFFF8000, 0xFFFFFFFE, 0xFFFFFFFF };
        foreach (uint a in edges)
            foreach (uint b in edges)
                yield return (a, b);
        var random = new Random(32);
        uint Any() => (uint)random.NextInt64(0x100000000) >> random.Next(32);
        for (int b = 0; b < 300; b++)
            for (int i = 0; i < 8; i++)
            {
                yield return (Any(), (uint)b);
                yield return (Any(), (uint)-b);
            }
        for (int i = 0; i < 25_000; i++)
            yield return (Any(), Any());
    }

    [Fact]
    public void Divide16MatchesTheReference()
    {
        var current = new Runtime("Current.asm");
        var reference = new Runtime("Reference.asm");
        var multiply = new Runtime("Current.asm");
        int count = 0;
        foreach (var (a, b) in Cases16())
        {
            foreach (string method in new[] { "Div16", "Mod16" })
            {
                uint got = current.Call(method, a, b, 2);
                uint want = reference.Call(method, a, b, 2);
                Assert.True(got == want, $"{method}(0x{a:X4}, 0x{b:X4}): 0x{got:X4}, the reference 0x{want:X4}");
                if (b != 0)
                {
                    short x = (short)a, y = (short)b;
                    uint c = method == "Div16" ? (ushort)(short)(x / y) : (ushort)(short)(x % y);
                    Assert.True(got == c, $"{method}({x}, {y}): 0x{got:X4}, C 0x{c:X4}");
                }
            }
            // Mul16 is C's product (the low 16 bits); the unsigned routines (cc calls them when it knows
            // both sides are not negative) are C's on unsigned ints
            uint product = multiply.Call("Mul16", a, b, 2);
            Assert.True(product == (ushort)(a * b), $"Mul16({(short)a}, {(short)b}): 0x{product:X4}, C 0x{(ushort)(a * b):X4}");
            product = multiply.Call("Mul16U", a, b, 2);
            Assert.True(product == (ushort)(a * b), $"Mul16U({a}, {b}): 0x{product:X4}, C 0x{(ushort)(a * b):X4}");
            if (b != 0)
            {
                uint quotient = multiply.Call("Div16U", a, b, 2), remainder = multiply.Call("Mod16U", a, b, 2);
                Assert.True(quotient == (uint)(a / b), $"Div16U({a}, {b}): {quotient}, C {a / b}");
                Assert.True(remainder == (uint)(a % b), $"Mod16U({a}, {b}): {remainder}, C {a % b}");
            }
            count++;
        }
        log.WriteLine($"{count:N0} pairs: {current.Cycles:N0} cycles, the reference {reference.Cycles:N0}");
    }

    [Fact]
    public void Divide32MatchesTheReference()
    {
        var current = new Runtime("Current.asm");
        var reference = new Runtime("Reference.asm");
        var multiply = new Runtime("Current.asm");
        int count = 0;
        foreach (var (a, b) in Cases32())
        {
            foreach (string method in new[] { "Div32", "Mod32" })
            {
                uint got = current.Call(method, a, b, 4);
                uint want = reference.Call(method, a, b, 4);
                Assert.True(got == want, $"{method}(0x{a:X8}, 0x{b:X8}): 0x{got:X8}, the reference 0x{want:X8}");
                if (b != 0)
                {
                    long x = (int)a, y = (int)b;
                    uint c = method == "Div32" ? (uint)(x / y) : (uint)(x % y);
                    Assert.True(got == c, $"{method}({x}, {y}): 0x{got:X8}, C 0x{c:X8}");
                }
            }
            // Mul32 negates as Div32 does: C's product (the low 32 bits)
            uint product = multiply.Call("Mul32", a, b, 4);
            Assert.True(product == a * b, $"Mul32({(int)a}, {(int)b}): 0x{product:X8}, C 0x{a * b:X8}");
            count++;
        }
        log.WriteLine($"{count:N0} pairs: {current.Cycles:N0} cycles, the reference {reference.Cycles:N0}");
    }
}
