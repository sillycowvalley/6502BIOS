using System.Text;
using Hopper6502.Asm;
using Hopper6502.Emu;

namespace Hopper6502.Integration.Tests;

/// <summary>
/// <c>SMALLCODE</c> moves a program's code about and shares pieces of it (Docs/Assembler.md, Small code): programs made
/// at random do the same work with it as without it, on the emulated CPU.
/// </summary>
public class PackedProgramTests
{
    private const int Data = 0x3000, DataSize = 16, Kept = 4;

    /// <summary>The program runs m0, then writes the registers and flags after the data: an applet hands nothing back in them.</summary>
    private const string Start = "Hopper()\n{\n    m0();\n    STA 0x3010\n    STX 0x3011\n    STY 0x3012\n    PHP\n    PLA\n    AND #0x83\n    STA 0x3013\n}\n";

    [Fact]
    public void PackedProgramsDoTheSame()
    {
        int plainSize = 0, packedSize = 0;
        for (int seed = 1; seed <= 60; seed++)
        {
            string methods = Program(seed);
            var (plain, size) = Run(methods, "");
            var (packed, smaller) = Run(methods, "#define SMALLCODE\n");
            Assert.True(plain == packed, $"seed {seed}: {plain} is {packed} packed\n{methods}");
            plainSize += size;
            packedSize += smaller;
        }
        Assert.True(packedSize < plainSize * 0.97, $"{plainSize} bytes are {packedSize} packed");
    }

    /// <summary>Methods that load, store, compare, branch and loop, each calling only later ones, so that it ends.</summary>
    private static string Program(int seed)
    {
        var random = new Random(seed);
        int count = 5 + random.Next(30);
        var text = new StringBuilder(Start);
        for (int m = 0; m < count; m++)
        {
            text.Append($"m{m}()\n{{\n");
            Block(text, random, m, count, 0);
            text.Append("}\n");
        }
        return text.ToString();
    }

    private static void Block(StringBuilder text, Random random, int method, int count, int depth)
    {
        string indent = new(' ', 4 * (depth + 1));
        for (int n = 1 + random.Next(6); n > 0; n--)
        {
            string address = $"0x{Data + random.Next(DataSize):X4}";
            switch (random.Next(depth < 3 ? 14 : 10))
            {
                case 0: case 1: text.Append($"{indent}LD{"AXY"[random.Next(3)]} #{random.Next(4)}\n"); break;
                case 2: text.Append($"{indent}LD{"AXY"[random.Next(3)]} {address}\n"); break;
                case 3: case 4: text.Append($"{indent}ST{"AXY"[random.Next(3)]} {address}\n"); break;
                case 5: text.Append($"{indent}{new[] { "INX", "DEY", "INC A", "TAX", "TYA", "CLC", "SEC" }[random.Next(7)]}\n"); break;
                case 6: text.Append($"{indent}{new[] { "ADC", "SBC", "CMP", "EOR" }[random.Next(4)]} {address}\n"); break;
                case 7: case 8: case 9:
                    if (method + 1 < count) text.Append($"{indent}m{Math.Min(count - 1, method + 1 + random.Next(6))}();\n");
                    if (depth > 0 && random.Next(3) == 0) { text.Append($"{indent}return;\n"); return; }
                    break;
                case 10: case 11: case 12:
                    text.Append($"{indent}if ({new[] { "Z", "NZ", "C", "NC", "MI", "PL" }[random.Next(6)]})\n{indent}{{\n");
                    Block(text, random, method, count, depth + 1);
                    text.Append($"{indent}}}\n");
                    if (random.Next(2) == 0) break;
                    text.Append($"{indent}else\n{indent}{{\n");
                    Block(text, random, method, count, depth + 1);
                    text.Append($"{indent}}}\n");
                    break;
                default:
                    text.Append($"{indent}LDY #{1 + random.Next(3)}\n{indent}loop\n{indent}{{\n{indent}    PHY\n");
                    int start = text.Length;
                    Block(text, random, method, count, 3);
                    text.Replace("return;", "", start, text.Length - start);        // it would leave Y on the stack
                    text.Append($"{indent}    PLY\n{indent}    DEY\n{indent}    if (Z) {{ break; }}\n{indent}}}\n");
                    break;
            }
        }
    }

    /// <summary>What the program leaves in memory, and its size.</summary>
    private static (string State, int Size) Run(string methods, string define)
    {
        string path = Path.Combine(Path.GetTempPath(), "Packed.asm");
        string text = $"program Packed\n{{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n{define}{methods}}}\n";
        var result = Assembler.Assemble(path, new AssemblerOptions { ReadFile = p => p == path ? text : null });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        var memory = new FlatMemory();
        result.Memory.CopyTo(memory.Bytes, 0);
        for (int i = 0; i < DataSize; i++) memory.Bytes[Data + i] = (byte)(i * 37);
        const ushort home = 0x0200;
        var cpu = new Cpu65C02(memory) { PC = (ushort)result.Origin, SP = 0xFD, A = 1, X = 2, Y = 3 };
        memory.Bytes[0x1FE] = unchecked((byte)(home - 1));
        memory.Bytes[0x1FF] = (home - 1) >> 8;
        for (int steps = 0; cpu.PC != home; steps++)
        {
            Assert.True(steps < 20_000_000, "it does not end");
            cpu.Step();
        }
        return (Convert.ToHexString(memory.Bytes, Data, DataSize + Kept), result.End - result.Origin);
    }

    private sealed class FlatMemory : IBus
    {
        public byte[] Bytes { get; } = new byte[0x10000];
        public byte Read(ushort address) => Bytes[address];
        public void Write(ushort address, byte value) => Bytes[address] = value;
    }
}
