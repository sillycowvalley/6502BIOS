using System.Text;
using Hopper6502.Emu;

namespace Hopper6502.Asm.Tests;

/// <summary>
/// Programs that a packer could break (Data/Packed.txt), each built three ways: as written, packed (<c>SMALLCODE</c>), and
/// packed for the 6502 (<c>CPU_6502</c>). Each build is run from several memories, on a memory with ports that note what is done to
/// them, and must do the same.
/// </summary>
public class PackedProgramTests
{
    private const int Memories = 24;

    /// <summary>The programs in Data/Packed.txt: "=== name [words]", then the source of the methods.</summary>
    private static readonly Dictionary<string, (string[] Words, string Body)> Programs =
        ("\n" + File.ReadAllText(Path.Combine(TestPaths.Root, "tests", "Hopper6502.Asm.Tests", "Data", "Packed.txt")).Replace("\r", ""))
        .Split("\n=== ").Skip(1).Select(p => (Head: p[..p.IndexOf('\n')].Split(' '), Body: p[(p.IndexOf('\n') + 1)..]))
        .ToDictionary(p => p.Head[0], p => (p.Head[1..], p.Body));

    public static IEnumerable<object[]> Names => Programs.Keys.Select(n => new object[] { n });

    [Theory]
    [MemberData(nameof(Names))]
    public void APackedProgramDoesTheSame(string name)
    {
        var plain = Build(name, "CPU_65C02S", small: false);
        var packed = Build(name, "CPU_65C02S", small: true);
        Same(name, plain, packed, nmos: false);
    }

    [Theory]
    [MemberData(nameof(Names))]
    public void PackedForThe6502ItDoesTheSameOrDoesNotBuild(string name)
    {
        var (words, _) = Programs[name];
        var spelled = Build(name, "CPU_6502", small: true);
        if (words.Contains("needs65C02"))
        {
            Assert.Contains("the 6502 has no", Source.FirstError(spelled).Text);
            return;
        }
        Same(name, Build(name, "CPU_65C02S", small: false), spelled, nmos: true);
    }

    private static AssemblyResult Build(string name, string cpu, bool small)
    {
        var (words, body) = Programs[name];
        string text = "program Main" + (words.Contains("exports") ? " exports" : "") + "\n{\n#define " + cpu + "\n" + (words.Contains("rom") ? "" : "#define HOPPER_BIOS_APPLET\n")
            + (small ? "#define SMALLCODE\n" : "") + body + "}\n";
        string path = Source.PathOf("Main.asm");
        return Assembler.Assemble(path, new AssemblerOptions { Optimise = small, ReadFile = p => p == path ? text : null });
    }

    private static void Same(string name, AssemblyResult plain, AssemblyResult packed, bool nmos)
    {
        Source.Bytes(plain);
        Source.Bytes(packed);
        for (int memory = 0; memory < Memories; memory++)
        {
            string want = new Machine(plain, memory, Programs[name].Words, nmos: false).Run();
            Assert.Equal(want, new Machine(packed, memory, Programs[name].Words, nmos).Run());
        }
    }

    /// <summary>64K of memory with ports at 0x4000, 0xE000 and 0xE0, and a BIOS that notes its calls and changes what the real one may.</summary>
    private sealed class Machine : IBus
    {
        private const int Bios = 0xE100, Home = 0x0200, Limit = 100_000;
        private static readonly int[] OnlyOn65C02 =
        {
            0x04, 0x0C, 0x12, 0x14, 0x1A, 0x1C, 0x32, 0x34, 0x3A, 0x3C, 0x52, 0x5A, 0x64, 0x72, 0x74, 0x7A, 0x7C, 0x80, 0x89, 0x92, 0x9C, 0x9E, 0xB2, 0xCB,
            0xD2, 0xDA, 0xDB, 0xF2, 0xFA,
        };
        private readonly byte[] memory = new byte[0x10000];
        private readonly List<string> events = new();
        private readonly Cpu65C02 cpu;
        private readonly bool rom, irq, endless, nmos;
        private int reads, calls;

        public Machine(AssemblyResult program, int seed, string[] words, bool nmos)
        {
            (rom, irq, endless, this.nmos) = (words.Contains("rom"), words.Contains("irq"), words.Contains("endless"), nmos);
            var random = new Random(seed * 77 + 5);
            byte Any() => random.Next(4) switch { 0 => (byte)random.Next(4), 1 => (byte)(255 - random.Next(3)), 2 => (byte)(127 + random.Next(3)), _ => (byte)random.Next(256) };
            for (int i = 0; i < 0x100; i++) memory[i] = Any();
            for (int i = 0x3000; i < 0x3100; i++) memory[i] = Any();
            Array.Copy(program.Memory, program.Origin, memory, program.Origin, program.End - program.Origin);
            if (program.HasVectors) Array.Copy(program.Memory, 0xFFFA, memory, 0xFFFA, 6);
            (memory[0x22], memory[0x23]) = (Bios & 255, Bios >> 8);
            (memory[0x1FE], memory[0x1FF]) = ((Home - 1) & 255, (Home - 1) >> 8);
            cpu = new Cpu65C02(this)
            {
                PC = (ushort)program.Origin, SP = 0xFD, A = (byte)(seed * 3), X = (byte)(seed * 5), Y = (byte)(seed * 11),
                P = (byte)(0x34 | (seed & 1) | (seed & 2) << 6 | (seed & 4) >> 1),
            };
        }

        /// <summary>Runs the program and says what it did.</summary>
        public string Run()
        {
            for (int steps = 1; cpu.PC != Home && !cpu.Stopped; steps++)
            {
                if (steps > Limit) return endless ? string.Join(' ', events.Take(200)) : "it does not end";
                if (cpu.PC == Bios) { Call(); continue; }
                int op = memory[cpu.PC];
                if (rom && op == 0) break;                      // BRK, where a 6502's program ends
                if (nmos && (OnlyOn65C02.Contains(op) || (op & 7) == 7)) return $"0x{op:X2} at 0x{cpu.PC:X4} is not the 6502's";
                if (irq) cpu.IrqLine = steps % 7 == 0;
                cpu.Step();
                if (cpu.PC < 0x200) return "it runs wild";
            }
            var text = new StringBuilder();
            if (rom) text.Append($"A{cpu.A:X2} X{cpu.X:X2} Y{cpu.Y:X2} P{cpu.P & 0xC3:X2} S{cpu.SP:X2} ");
            else if (cpu.SP != 0xFF) return "the stack is wrong";
            void Memory(int at, int count) => text.Append(Convert.ToHexString(memory, at, count)).Append(' ');
            Memory(0x10, 16);
            Memory(0x59, 0xE0 - 0x59);
            Memory(0x3000, 0x100);
            return text.Append(string.Join(' ', events)).ToString();
        }

        public byte Read(ushort address)
        {
            if (!Port(address)) return memory[address];
            events.Add($"r{address:X}");
            return (byte)(++reads * 37 + address);
        }

        public byte Peek(ushort address) => memory[address];

        public void Write(ushort address, byte value)
        {
            if (Port(address) || address is >= 0x4000 and < 0x4010) events.Add($"w{address:X}={value:X2}");
            else memory[address] = value;
        }

        private static bool Port(int address) => address is >= 0xE0 and <= 0xFF or >= 0xE000 and <= 0xE01F;

        /// <summary>A BIOS call: notes what the call is given, then changes the registers and flags that a call may.</summary>
        private void Call()
        {
            int call = cpu.X;
            string a = ProgramFlow.CallsWithA.Contains(call) ? cpu.A.ToString("X2") : "-", y = ProgramFlow.CallsWithY.Contains(call) ? cpu.Y.ToString("X2") : "-";
            events.Add($"bios{call:X2} {a} {y} {Convert.ToHexString(memory, 0x10, 16)}");
            byte noise = (byte)(call * 7 + ++calls * 13);
            if (!ProgramFlow.CallsKeepingA.Contains(call)) cpu.A = noise;
            cpu.X = (byte)(noise * 5 + 1);
            cpu.P = (byte)((cpu.P & 0x3C) | (cpu.A == 0 ? 2 : 0) | (cpu.A & 0x80) | (noise >> 2 & 1) | (noise & 8) << 3);
            memory[0x10] ^= noise;
            memory[0x16] = noise;
            memory[0x1A]++;
            int to = memory[0x1A] | memory[0x1B] << 8;
            if (ProgramFlow.CallsWriting.Contains(call) && to is >= 0x60 and < 0x68) memory[to] = noise;
            int back = memory[0x100 + (byte)(cpu.SP + 1)] | memory[0x100 + (byte)(cpu.SP + 2)] << 8;
            cpu.SP += 2;
            cpu.PC = (ushort)(back + 1);
        }
    }

    [Fact]
    public void ThePackerKnowsWhatEachBiosCallTakesAndGives()
    {
        // Interface/BIOSInterface.asm: "Name = 0x1A,  // In: A = character | Out: C = success"
        var calls = File.ReadLines(Path.Combine(TestPaths.Root, "Interface", "BIOSInterface.asm"))
            .Select(l => System.Text.RegularExpressions.Regex.Match(l, @"^\s*\w+ = 0x([0-9A-F]{2}),\s*//(.*)$")).Where(m => m.Success)
            .Select(m => (Call: Convert.ToInt32(m.Groups[1].Value, 16), Parts: m.Groups[2].Value.Split('|'))).ToList();
        Assert.True(calls.Count > 50);
        int[] That(string part, string register) =>
            calls.Where(c => c.Parts.Any(p => p.Trim().StartsWith(part) && System.Text.RegularExpressions.Regex.IsMatch(p, $@"\b{register} = "))).Select(c => c.Call).ToArray();
        Assert.Equal(That("In:", "A"), ProgramFlow.CallsWithA);
        Assert.Equal(That("In:", "Y"), ProgramFlow.CallsWithY);
        Assert.Equal(That("Out:", "C"), ProgramFlow.CallsGivingC);
    }
}
