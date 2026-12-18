using System.Text;
using Hopper6502.Hopper;
using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>A fact that is skipped unless HOPPER6502_OPCODE_AUDIT names the file the audit writes.</summary>
public sealed class OpcodeAuditFactAttribute : FactAttribute
{
    /// <summary>Sets Skip when no report file is named.</summary>
    public OpcodeAuditFactAttribute()
    {
        if (string.IsNullOrEmpty(Environment.GetEnvironmentVariable("HOPPER6502_OPCODE_AUDIT")))
            Skip = "Set HOPPER6502_OPCODE_AUDIT to the file the opcode audit writes (a Markdown report)";
    }
}

/// <summary>
/// The Hopper VM's opcode audit (measurement only; it takes some minutes, so it runs only when asked):
/// <list type="bullet">
/// <item>static counts: each opcode, and each pair and triple of instructions with no label between
/// them, in every Hopper program (the samples, the test programs, the benchmarks);</item>
/// <item>dynamic counts: each opcode dispatched, and each pair and triple that ran one straight after
/// the other (the second at the byte after the first), in each benchmark under hvm or hvmf;</item>
/// <item>what each fused or specialised opcode saves: the benchmark run again with that opcode put
/// back as the instructions it stands for (its <see cref="Expansions"/>), the cycles compared.</item>
/// </list>
/// The report is Markdown, written to the file HOPPER6502_OPCODE_AUDIT names.
/// </summary>
public class OpcodeAuditTests
{
    private readonly ITestOutputHelper log;
    public OpcodeAuditTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>The benchmarks: file, the name on the card, the VM.</summary>
    private static readonly (string File, string Name, string Vm)[] Benchmarks =
    {
        ("Benchmarks/Sieve.hs", "hsieve", "hvm"), ("Benchmarks/Fibo.hs", "hfibo", "hvm"),
        ("Benchmarks/Mandelbrot.hs", "hmandel", "hvm"), ("Benchmarks/NRL.hs", "hnrl", "hvm"),
        ("Benchmarks/Crunch.hs", "hcrunch", "hvm"), ("Benchmarks/FMandelbrot.hs", "hfmandel", "hvmf"),
    };

    /// <summary>
    /// The ordinary programs (not benchmarks), each run with its arguments: the samples, Bits, and
    /// the corpus (tests/TestData/Hopper/Corpus: programs from sillycowvalley/hopper, ported). The
    /// programs HopperTests compiles are counted statically too (<see cref="HopperTests.Captured"/>).
    /// </summary>
    private static readonly (string File, string Name, string Args)[] Ordinary =
    {
        ("Applets/Hopper/Samples/Hello.hs", "hello", ""), ("Applets/Hopper/Samples/Records.hs", "records", ""),
        ("Applets/Hopper/Samples/Delegates.hs", "delegates", ""), ("Applets/Hopper/Samples/Files.hs", "files", ""),
        ("tests/TestData/Hopper/Bits.hs", "bits", ""),
        ("tests/TestData/Hopper/Corpus/TestStrings.hs", "teststrings", ""),
        ("tests/TestData/Hopper/Corpus/TestNumbers.hs", "testnumbers", ""),
        ("tests/TestData/Hopper/Corpus/TestFiles.hs", "testfiles", ""),
        ("tests/TestData/Hopper/Corpus/Dir.hs", "dir", " /bin"),
        ("tests/TestData/Hopper/Corpus/CD.hs", "cd", " /bin"),
        ("tests/TestData/Hopper/Corpus/HELP.hs", "help", ""),
        ("tests/TestData/Hopper/Corpus/hexdump.hs", "hexdump", " /bin/hvm"),
        ("tests/TestData/Hopper/Corpus/PiSpigot.hs", "pispigot", ""),
        ("tests/TestData/Hopper/Corpus/Primes.hs", "primes", ""),
        ("tests/TestData/Hopper/Corpus/Newton.hs", "newton", ""),
        ("tests/TestData/Hopper/Corpus/Switch.hs", "switch", ""),
        ("Applets/Hopper/Samples/Basic/basic.hs", "basic", " sieve.bas"),
        ("Applets/Hopper/Samples/Basic/basic.hs", "gibl", " nrl.bas"),
        ("Applets/Hopper/Samples/Tetris/tetris.hs", "tetris", " -d"),
    };

    /// <summary>The files an ordinary program reads, put on the card beside it: the name there, the file in the repository.</summary>
    private static readonly Dictionary<string, (string Name, string File)[]> Inputs = new()
    {
        ["basic"] = new[] { ("sieve.bas", "Applets/Hopper/Samples/Basic/sieve.bas") },
        ["gibl"] = new[] { ("nrl.bas", "Applets/GIBL/Samples/nrl.bas") },
    };

    /// <summary>The cycles a trace may run: Tetris playing itself (-d) runs 3000 frames, so its trace is cut.</summary>
    private static readonly Dictionary<string, long> Limits = new()
    {
        ["tetris"] = 150_000_000,
        ["gibl"] = 400_000_000,
    };

    /// <summary>
    /// Each fused or specialised opcode, as the instructions it stands for: $1, $2 ... are its
    /// operands. "Kind" says what it is: fused (instructions in one), typed (a byte array's form),
    /// proved (a form without the bounds test). Null for the array stores: their unfused form pushes
    /// the index before the value, which no rewrite of the one instruction can give.
    /// </summary>
    private static readonly Dictionary<string, (string Kind, string? Text)> Expansions = new()
    {
        ["PUSHL2"] = ("fused", "PUSHL $1|PUSHL $2"),
        ["MOVL"] = ("fused", "PUSHL $1|STL $2"),
        ["PADDI"] = ("fused", "PUSHL $1|ADDI $2"),
        ["PADDUI"] = ("fused", "PUSHL $1|ADDUI $2"),
        ["PSUBI"] = ("fused", "PUSHL $1|SUBI $2"),
        ["PSUBUI"] = ("fused", "PUSHL $1|SUBUI $2"),
        ["MULLL"] = ("fused", "PUSHL $1|PUSHL $2|MUL"),
        ["DIVLL"] = ("fused", "PUSHL $1|PUSHL $2|DIV"),
        ["DIVIB"] = ("fused", "PUSHIB $1|DIV"),
        ["ADDI"] = ("fused", "PUSHIB $1|ADD"),
        ["ADDUI"] = ("fused", "PUSHIB $1|ADDU"),
        ["SUBI"] = ("fused", "PUSHIB $1|SUB"),
        ["SUBUI"] = ("fused", "PUSHIB $1|SUBU"),
        ["INCL"] = ("fused", "PUSHL $1|ADDI 1|STL $1"),
        ["INCLU"] = ("fused", "PUSHL $1|ADDUI 1|STL $1"),
        ["DECL"] = ("fused", "PUSHL $1|SUBI 1|STL $1"),
        ["DECLU"] = ("fused", "PUSHL $1|SUBUI 1|STL $1"),
        ["ADDLL"] = ("fused", "PUSHL $1|PUSHL $2|ADD|STL $1"),
        ["ADDULL"] = ("fused", "PUSHL $1|PUSHL $2|ADDU|STL $1"),
        ["ADDLLJLELI"] = ("fused", "ADDLL $1 $2|JLELI $1 $3 $4"),
        ["INCJLELI"] = ("fused", "INCL $1|JLELI $1 $2 $3"),
        ["ADDLW"] = ("fused", "PUSHLL $1|PUSHL $2|WIDEN|ADDL|STLL $1"),
        ["ADDLWINCJLELI"] = ("fused", "ADDLW $1 $2|INCJLELI $3 $4 $5"),
        ["JEQLI"] = ("fused", "PUSHL $1|PUSHI $2|JEQ $3"),
        ["JNELI"] = ("fused", "PUSHL $1|PUSHI $2|JNE $3"),
        ["JLTLI"] = ("fused", "PUSHL $1|PUSHI $2|JLT $3"),
        ["JLELI"] = ("fused", "PUSHL $1|PUSHI $2|JLE $3"),
        ["JGTLI"] = ("fused", "PUSHL $1|PUSHI $2|JGT $3"),
        ["JGELI"] = ("fused", "PUSHL $1|PUSHI $2|JGE $3"),
        ["JLTULI"] = ("fused", "PUSHL $1|PUSHI $2|JLTU $3"),
        ["JLEULI"] = ("fused", "PUSHL $1|PUSHI $2|JLEU $3"),
        ["JGTULI"] = ("fused", "PUSHL $1|PUSHI $2|JGTU $3"),
        ["JGEULI"] = ("fused", "PUSHL $1|PUSHI $2|JGEU $3"),
        ["JEQ"] = ("fused", "EQ|JNZB $1"),
        ["JNE"] = ("fused", "NE|JNZB $1"),
        ["JLT"] = ("fused", "LT|JNZB $1"),
        ["JLE"] = ("fused", "LE|JNZB $1"),
        ["JGT"] = ("fused", "GT|JNZB $1"),
        ["JGE"] = ("fused", "GE|JNZB $1"),
        ["JLTU"] = ("fused", "LTU|JNZB $1"),
        ["JLEU"] = ("fused", "LEU|JNZB $1"),
        ["JGTU"] = ("fused", "GTU|JNZB $1"),
        ["JGEU"] = ("fused", "GEU|JNZB $1"),
        ["AGETGL"] = ("fused", "PUSHL $2|AGETG $1"),
        ["AGETLL"] = ("fused", "PUSHL $2|AGETL $1"),
        ["ASETGL"] = ("fused", null),
        ["ASETLL"] = ("fused", null),
        ["ASETGLI"] = ("fused", "PUSHIB $1|ASETGL $2 $3"),
        ["ASETGLIB"] = ("fused", "PUSHIB $1|ASETGLB $2 $3"),
        ["AGETGLBJZB"] = ("fused", "AGETGLB $1 $2|JZB $3"),
        ["RETL"] = ("fused", "PUSHL $1|RET1 $2"),
        ["STLJMPB"] = ("fused", "STL $1|JMPB $2"),
        ["PUSHLCALL"] = ("fused", "PUSHL $1|CALL $2"),
        ["RET0"] = ("fused", "PUSHI0|RET1 $1"),
        ["ADDSTL"] = ("fused", "ADD|STL $1"),
        ["STLPUSHL2"] = ("fused", "STL $1|PUSHL2 $2 $3"),
        ["FADDL"] = ("fused", "PUSHLL $1|FADD"),
        ["FSUBL"] = ("fused", "PUSHLL $1|FSUB"),
        ["FMULL"] = ("fused", "PUSHLL $1|FMUL"),
        ["AGETGLB"] = ("typed", "AGETGL $1 $2"),
        ["ASETGLB"] = ("typed", "ASETGL $1 $2"),
        ["AGETLLB"] = ("typed", "AGETLL $1 $2"),
        ["ASETLLB"] = ("typed", "ASETLL $1 $2"),
        ["ASETGLIBU"] = ("proved", "ASETGLIB $1 $2 $3"),
        ["AGETGLBJZBU"] = ("proved", "AGETGLBJZB $1 $2 $3"),
    };

    private sealed class Trace
    {
        public long Cycles;
        public readonly Dictionary<string, long> Ops = new();
        public readonly Dictionary<string, long> Pairs = new();
        public readonly Dictionary<string, long> Triples = new();
    }

    private sealed class Statics
    {
        public readonly Dictionary<string, long> Ops = new();
        public readonly Dictionary<string, long> Pairs = new();
        public readonly Dictionary<string, long> Triples = new();
    }

    private static HopperResult Compile(string file)
    {
        var result = HopperCompiler.Compile(TestPaths.Repo(file),
            new HopperOptions { Root = TestPaths.Repo("Applets/Hopper") });
        Assert.True(result.Success, file + ": " + string.Join("\n", result.Messages));
        return result;
    }

    /// <summary>An instruction line's mnemonic and operands, or null for a label, a directive, a blank or a data line.</summary>
    private static (string Op, string[] Args)? Instruction(string line)
    {
        string t = line;
        int semi = t.IndexOf(';');
        if (semi >= 0) t = t[..semi];
        if (t.Length == 0 || !char.IsWhiteSpace(t[0])) return null;      // labels, directives and data start the line
        var words = t.Split(new[] { ' ', '\t' }, StringSplitOptions.RemoveEmptyEntries);
        if (words.Length == 0 || !OpCodes.TryParse(words[0], out _)) return null;
        return (words[0], words[1..]);
    }

    private static void Add(Dictionary<string, long> d, string key, long n = 1) => d[key] = d.GetValueOrDefault(key) + n;

    private static void CountStatic(string hasm, Statics s)
    {
        string? a = null, b = null;
        foreach (var line in hasm.Split('\n'))
        {
            var ins = Instruction(line);
            if (ins == null)
            {
                if (line.Length > 0 && !char.IsWhiteSpace(line[0])) { a = null; b = null; }   // a label or a new function
                continue;
            }
            string op = ins.Value.Op;
            if (op == "LINE") continue;
            Add(s.Ops, op);
            if (b != null) Add(s.Pairs, b + " " + op);
            if (a != null && b != null) Add(s.Triples, a + " " + b + " " + op);
            a = b; b = op;
        }
    }

    /// <summary>Puts the program on a fresh card beside hvm and hvmf.</summary>
    private static BiosMachine Machine(string name, byte[] program)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvm", Builds.Applet("Hopper/VM/hvm.asm").Image, true);
        m.Disk.Write("bin/hvmf", Builds.Applet("Hopper/VM/hvmf.asm").Image, true);
        m.Disk.Write(name, program, (byte)0x20);
        foreach (var (disk, file) in Inputs.GetValueOrDefault(name) ?? Array.Empty<(string, string)>())
            m.Disk.Write(disk, File.ReadAllBytes(TestPaths.Repo(file)), (byte)0x20);
        m.Boot();
        return m;
    }

    /// <summary>Runs the program as the benchmarks are timed: from the line after the command to the prompt.</summary>
    private static long Time(string vm, string name, byte[] program, out string text)
    {
        var m = Machine(name, program);
        m.Mark();
        m.Type(vm + " " + name + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        text = BoardConsole.BeforePrompt(m.WaitFor("$ ", 20_000_000_000)).Replace("\r", "");
        return m.LastMatchCycle - start;
    }

    /// <summary>Runs the program one instruction at a time, counting what the VM dispatches.</summary>
    private static Trace Run(string vm, string name, byte[] program, string args = "")
    {
        var symbols = Builds.Applet($"Hopper/VM/{vm}.asm").Constants;
        int tramp = Symbol(symbols, "Runtime.TRAMP"), jvl = Symbol(symbols, "Runtime.JVL");
        int etramp = Symbol(symbols, "Runtime.ETRAMP"), ejvl = Symbol(symbols, "Runtime.EJVL");
        int codeH = Symbol(symbols, "Runtime.CODEH");
        var m = Machine(name, program);
        var trace = new Trace();
        int start = m.Output.Length;
        m.Type(vm + " " + name + args + "\r");
        long begin = m.Cycles, limit = m.Cycles + Limits.GetValueOrDefault(name, 4_000_000_000);
        string? a = null, b = null;
        int nextAt = -1, pendingAt = -1;
        bool ext = false;
        int steps = 0;
        while (m.Cycles < limit)
        {
            if (++steps % 4096 == 0 && m.Output.IndexOf("$ ", start, StringComparison.Ordinal) >= 0) break;
            int pc = m.Board.Cpu.PC;
            string? op = null;
            int at = -1;
            if (pc == tramp)
            {
                int o = m.Sbc.PeekRam((ushort)jvl);
                int address = m.Sbc.PeekRam((ushort)codeH) * 256 + m.Board.Cpu.Y - 1;
                if (o == (int)OpCode.EXT) { ext = true; pendingAt = address; }
                else { op = Name(o); at = address; }
            }
            else if (pc == etramp && ext)
            {
                op = Name(0x100 | m.Sbc.PeekRam((ushort)ejvl));
                at = pendingAt;
                ext = false;
            }
            if (op != null)
            {
                Add(trace.Ops, op);
                if (at != nextAt) { a = null; b = null; }          // a jump, a call or a return came between
                if (b != null) Add(trace.Pairs, b + " " + op);
                if (a != null && b != null) Add(trace.Triples, a + " " + b + " " + op);
                a = b; b = op;
                nextAt = OpCodes.TryParse(op, out var code) ? at + OpCodes.SizeOf(code) : -1;
            }
            m.Board.Step();
        }
        trace.Cycles = m.Cycles - begin;
        return trace;
    }

    private static int Symbol(Dictionary<string, long> constants, string name) =>
        constants.TryGetValue(name, out long value) ? (int)value : throw new InvalidOperationException(name + " is not among the VM's constants");

    private static string Name(int op) => Enum.IsDefined(typeof(OpCode), (ushort)op) ? ((OpCode)op).ToString() : $"0x{op:X3}";

    /// <summary>The program's hasm with every <paramref name="op"/> put back as the instructions it stands for.</summary>
    private static string Expand(string hasm, string op, string text)
    {
        var sb = new StringBuilder();
        foreach (var line in hasm.Split('\n'))
        {
            var ins = Instruction(line);
            if (ins == null || ins.Value.Op != op) { sb.Append(line).Append('\n'); continue; }
            var args = ins.Value.Args;
            foreach (var part in text.Split('|'))
            {
                string p = part;
                for (int i = args.Length; i >= 1; i--) p = p.Replace("$" + i, args[i - 1]);
                sb.Append("    ").Append(p).Append('\n');
            }
        }
        return sb.ToString();
    }

    [OpcodeAuditFact]
    public void Audit()
    {
        string report = Environment.GetEnvironmentVariable("HOPPER6502_OPCODE_AUDIT")!;
        var benchStatic = new Statics();
        var ordinaryStatic = new Statics();
        var perBenchStatic = new Dictionary<string, Statics>();
        var traces = new Dictionary<string, Trace>();
        var hasms = new Dictionary<string, string>();
        var baseCycles = new Dictionary<string, long>();
        var baseText = new Dictionary<string, string>();

        foreach (var (file, name, args) in Ordinary)
        {
            var result = Compile(file);
            CountStatic(result.Hasm, ordinaryStatic);
            byte[] bytes = result.Program!.ToBytes();
            traces[name] = Run((bytes[3] & 1) != 0 ? "hvmf" : "hvm", name, bytes, args);
            log.WriteLine($"{name}: traced, {traces[name].Ops.Values.Sum():N0} instructions");
        }
        // the programs HopperTests compiles (each test's program), counted statically
        var tested = new Statics();
        int testedPrograms = CountTestedPrograms(tested);
        log.WriteLine($"HopperTests: {testedPrograms} programs");
        foreach (var (file, name, vm) in Benchmarks)
        {
            var result = Compile(file);
            hasms[name] = result.Hasm;
            CountStatic(result.Hasm, benchStatic);
            perBenchStatic[name] = new Statics();
            CountStatic(result.Hasm, perBenchStatic[name]);
            byte[] bytes = result.Program!.ToBytes();
            baseCycles[name] = Time(vm, name, bytes, out var text);
            baseText[name] = text;
            traces[name] = Run(vm, name, bytes);
            log.WriteLine($"{name}: {baseCycles[name]:N0} cycles, traced");
        }

        // what each fused or specialised opcode saves, where a benchmark runs it
        var saved = new Dictionary<(string Op, string Bench), long?>();
        foreach (var (op, (kind, text)) in Expansions)
        {
            foreach (var (file, name, vm) in Benchmarks)
            {
                if (traces[name].Ops.GetValueOrDefault(op) == 0) continue;
                if (text == null) { saved[(op, name)] = null; continue; }
                var assembled = Hasm.Assemble(Expand(hasms[name], op, text));
                if (assembled.Program == null) { saved[(op, name)] = null; log.WriteLine($"{op} in {name}: {string.Join("; ", assembled.Messages)}"); continue; }
                long cycles = Time(vm, name, assembled.Program.ToBytes(), out var output);
                Assert.Equal(baseText[name], output);
                saved[(op, name)] = cycles - baseCycles[name];
                log.WriteLine($"{op} in {name}: {cycles - baseCycles[name]:N0}");
            }
        }

        var benches = Benchmarks.Select(b => b.Name).ToArray();
        var five = benches.Where(b => b != "hfmandel").ToArray();
        string Short(string name) => name[1..];
        var sb = new StringBuilder();
        sb.AppendLine("# Hopper VM opcode audit");
        sb.AppendLine();
        sb.AppendLine("Written by `OpcodeAuditTests` (set HOPPER6502_OPCODE_AUDIT to this file's path). Cycles on the emulated v2 board.");
        sb.AppendLine($"Static counts are instructions in the compiled programs: the benchmarks ({string.Join(", ", benches.Select(Short))}); the ordinary programs ({string.Join(", ", Ordinary.Select(o => o.Name))}), each with the library code it uses; and the {testedPrograms} programs HopperTests compiles (static only: \"Static: tests\").");
        sb.AppendLine("Dynamic counts are instructions the VM dispatched in a run. A pair or triple counts only when each instruction is at the byte after the one before it.");
        sb.AppendLine();
        sb.AppendLine("Benchmark cycles: " + string.Join(", ", benches.Select(b => $"{Short(b)} {baseCycles[b]:N0}")) + ".");
        sb.AppendLine();
        sb.AppendLine("Instructions dispatched: " + string.Join(", ", traces.Select(t => $"{(benches.Contains(t.Key) ? Short(t.Key) : t.Key)} {t.Value.Ops.Values.Sum():N0}")) + ".");
        sb.AppendLine();
        sb.AppendLine($"Rankings are over the five integer benchmarks ({string.Join(", ", five.Select(Short))}); fmandel (hvmf) is shown beside them.");
        sb.AppendLine();

        // 1. the fused and specialised opcodes
        sb.AppendLine("## 1. Fused and specialised opcodes");
        sb.AppendLine();
        sb.AppendLine("Saved: the benchmark's cycles with the opcode put back as its instructions, less its cycles now (exact, a whole run each). Per run: saved / the dynamic count. n/a: an array store (no rewrite of the one instruction gives its unfused form) or a rewrite that does not assemble.");
        sb.AppendLine();
        sb.AppendLine("| Opcode | Kind | Stands for | Static: ordinary | Static: tests | Static: benchmarks | Runs: ordinary | " + string.Join(" | ", benches.Select(b => "Runs " + Short(b))) + " | Per run | " + string.Join(" | ", benches.Select(b => "Saved " + Short(b))) + " | Saved, the five | Pays on |");
        sb.AppendLine("|---|---|---|---:|---:|---:|---:|" + string.Concat(benches.Select(_ => "---:|")) + "---:|" + string.Concat(benches.Select(_ => "---:|")) + "---:|---|");
        var rows = Expansions.Select(kv =>
        {
            long total = five.Sum(b => saved.GetValueOrDefault((kv.Key, b)) ?? 0);
            long all = benches.Sum(b => saved.GetValueOrDefault((kv.Key, b)) ?? 0);
            return (Op: kv.Key, kv.Value.Kind, kv.Value.Text, Total: total, All: all);
        }).OrderByDescending(r => r.Total).ThenByDescending(r => r.All).ThenByDescending(r => benches.Sum(b => traces[b].Ops.GetValueOrDefault(r.Op)));
        foreach (var r in rows)
        {
            long runs = 0, cyc = 0;
            foreach (var b in benches)
                if (saved.GetValueOrDefault((r.Op, b)) is long s) { runs += traces[b].Ops.GetValueOrDefault(r.Op); cyc += s; }
            var pays = benches.Where(b => (saved.GetValueOrDefault((r.Op, b)) ?? 0) > 0).Select(Short).ToList();
            string where = pays.Count == 0 ? "none" : pays.Count == 1 ? "**" + pays[0] + " only**" : string.Join(", ", pays);
            sb.AppendLine($"| `{r.Op}` | {r.Kind} | {(r.Text == null ? "(index before the value)" : "`" + r.Text.Replace("|", "; ") + "`")} | {ordinaryStatic.Ops.GetValueOrDefault(r.Op)} | {tested.Ops.GetValueOrDefault(r.Op)} | {benchStatic.Ops.GetValueOrDefault(r.Op)} | {OrdinaryRuns(traces, r.Op):N0} | "
                + string.Join(" | ", benches.Select(b => traces[b].Ops.GetValueOrDefault(r.Op).ToString("N0")))
                + $" | {(runs > 0 ? ((double)cyc / runs).ToString("F1") : "")} | "
                + string.Join(" | ", benches.Select(b => saved.TryGetValue((r.Op, b), out var s) ? (s is long v ? v.ToString("N0") : "n/a") : ""))
                + $" | {r.Total:N0} | {where} |");
        }
        sb.AppendLine();

        // 2. candidates: pairs and triples that ran, not already one opcode
        double perBoundary = MedianPerBoundary(saved, traces, benches);
        sb.AppendLine("## 2. Candidate pairs and triples (not fused now)");
        sb.AppendLine();
        sb.AppendLine($"Estimated saving: {perBoundary:F0} cycles for each instruction a fusion removes (the median, per instruction removed, of section 1's measured fusions), times the dynamic count. Flow instructions (a jump, a call, a return) end a sequence only at their end.");
        sb.AppendLine();
        sb.AppendLine("### Ranked by the five benchmarks");
        sb.AppendLine();
        string seqHeader = "| Sequence | Static: ordinary | Static: tests | Static: benchmarks | Runs: ordinary | " + string.Join(" | ", benches.Select(b => "Runs " + Short(b))) + " | Estimated saving, the five | Pays on |";
        string seqRule = "|---|---:|---:|---:|---:|" + string.Concat(benches.Select(_ => "---:|")) + "---:|---|";
        sb.AppendLine(seqHeader);
        sb.AppendLine(seqRule);
        var sequences = new Dictionary<string, long>();
        foreach (var b in benches)
        {
            foreach (var (k, n) in traces[b].Pairs) Add(sequences, k, n);
            foreach (var (k, n) in traces[b].Triples) Add(sequences, k, n);
        }
        var candidates = sequences.Keys
            .Where(k => !k.Split(' ')[..^1].Any(IsFlow))
            .Select(k =>
            {
                int removed = k.Split(' ').Length - 1;
                long runs = five.Sum(b => Dynamic(traces[b], k));
                return (Seq: k, Runs: runs, Est: (long)(runs * removed * perBoundary));
            })
            .Where(c => c.Runs > 0)
            .OrderByDescending(c => c.Est).Take(40).ToList();
        foreach (var watched in new[] { "PSUBUI CALL", "PSUBI CALL", "PUSHL CALL" })
            if (!candidates.Any(c => c.Seq == watched))
            {
                long runs = five.Sum(b => Dynamic(traces[b], watched));
                candidates.Add((watched, runs, (long)(runs * perBoundary)));
            }
        void SequenceRow((string Seq, long Runs, long Est) c)
        {
            var pays = five.Where(b => Dynamic(traces[b], c.Seq) * 100 >= c.Runs * 5).Select(Short).ToList();   // 5% of its runs or more
            string where = c.Runs == 0 ? "none" : pays.Count == 1 ? "**" + pays[0] + " only**" : string.Join(", ", pays);
            sb.AppendLine($"| `{c.Seq}` | {StaticOf(ordinaryStatic, c.Seq)} | {StaticOf(tested, c.Seq)} | {StaticOf(benchStatic, c.Seq)} | {OrdinarySequenceRuns(traces, c.Seq):N0} | "
                + string.Join(" | ", benches.Select(b => Dynamic(traces[b], c.Seq).ToString("N0"))) + $" | {c.Est:N0} | {where} |");
        }
        foreach (var c in candidates) SequenceRow(c);
        sb.AppendLine();

        // the same, ranked by what the ordinary programs run and what the tests' programs hold: common code
        sb.AppendLine("### Ranked by the ordinary programs (runs, then the static count in them and the tests' programs)");
        sb.AppendLine();
        sb.AppendLine(seqHeader);
        sb.AppendLine(seqRule);
        var ordinarySequences = new HashSet<string>();
        foreach (var o in Ordinary)
        {
            foreach (var k in traces[o.Name].Pairs.Keys) ordinarySequences.Add(k);
            foreach (var k in traces[o.Name].Triples.Keys) ordinarySequences.Add(k);
        }
        foreach (var k in ordinaryStatic.Pairs.Keys.Concat(tested.Pairs.Keys)) ordinarySequences.Add(k);
        var common = ordinarySequences
            .Where(k => !k.Split(' ')[..^1].Any(IsFlow))
            .Select(k => (Seq: k, Ord: OrdinarySequenceRuns(traces, k), Stat: StaticOf(ordinaryStatic, k) + StaticOf(tested, k)))
            .OrderByDescending(c => c.Ord).ThenByDescending(c => c.Stat).Take(30);
        foreach (var c in common)
        {
            long runs = five.Sum(b => Dynamic(traces[b], c.Seq));
            SequenceRow((c.Seq, runs, (long)(runs * (c.Seq.Split(' ').Length - 1) * perBoundary)));
        }
        sb.AppendLine();

        // 3. the primary opcodes that run least
        sb.AppendLine("## 3. Primary opcodes by dynamic count (the coldest first)");
        sb.AppendLine();
        sb.AppendLine("Runs over the six benchmarks (fmandel included) and the ordinary programs. A primary opcode costs 22 cycles less a run than one behind EXT.");
        sb.AppendLine();
        sb.AppendLine("| Opcode | Byte | Runs: benchmarks | Runs: ordinary | Static: benchmarks | Static: ordinary | Static: tests | Cost behind EXT (benchmarks and ordinary) |");
        sb.AppendLine("|---|---|---:|---:|---:|---:|---:|---:|");
        var primaries = Enum.GetValues<OpCode>().Where(o => !OpCodes.IsExtended(o) && o != OpCode.EXT && o != OpCode.HALT)
            .Select(o =>
            {
                string n = o.ToString();
                long rb = benches.Sum(b => traces[b].Ops.GetValueOrDefault(n));     // fmandel included: a float opcode's slot is for it
                long ro = Ordinary.Sum(p => traces[p.Name].Ops.GetValueOrDefault(n));
                return (Name: n, Code: (int)o, Bench: rb, Ord: ro);
            })
            .OrderBy(p => p.Bench + p.Ord).ThenBy(p => ordinaryStatic.Ops.GetValueOrDefault(p.Name) + tested.Ops.GetValueOrDefault(p.Name)).ThenBy(p => p.Code).Take(70);
        foreach (var p in primaries)
            sb.AppendLine($"| `{p.Name}` | 0x{p.Code:X2} | {p.Bench:N0} | {p.Ord:N0} | {benchStatic.Ops.GetValueOrDefault(p.Name)} | {ordinaryStatic.Ops.GetValueOrDefault(p.Name)} | {tested.Ops.GetValueOrDefault(p.Name)} | {(p.Bench + p.Ord) * 22:N0} |");
        sb.AppendLine();

        File.WriteAllText(report, sb.ToString());
        log.WriteLine(sb.ToString());
    }

    private static long OrdinaryRuns(Dictionary<string, Trace> traces, string op) => Ordinary.Sum(o => traces[o.Name].Ops.GetValueOrDefault(op));

    private static long OrdinarySequenceRuns(Dictionary<string, Trace> traces, string seq) => Ordinary.Sum(o => Dynamic(traces[o.Name], seq));

    /// <summary>
    /// Runs each of HopperTests' facts and theories with <see cref="HopperTests.Captured"/> set, so
    /// each program its tests compile is kept, then counts those programs statically.
    /// </summary>
    private int CountTestedPrograms(Statics s)
    {
        var captured = new List<string>();
        HopperTests.Captured = captured;
        try
        {
            var tests = new HopperTests(log);
            foreach (var method in typeof(HopperTests).GetMethods())
            {
                var rows = new List<object?[]>();
                if (method.GetCustomAttributes(typeof(FactAttribute), false).Length > 0 && method.GetParameters().Length == 0) rows.Add(Array.Empty<object?>());
                foreach (InlineDataAttribute data in method.GetCustomAttributes(typeof(InlineDataAttribute), false))
                    rows.AddRange(data.GetData(method));
                foreach (var row in rows)
                {
                    try { method.Invoke(tests, row); }
                    catch (System.Reflection.TargetInvocationException) { }      // a test's own assertion: its program is kept all the same
                }
            }
        }
        finally { HopperTests.Captured = null; }
        foreach (var source in captured.Distinct())
        {
            var result = HopperTests.Compile(source);
            CountStatic(result.Hasm, s);
        }
        return captured.Distinct().Count();
    }

    private static bool IsFlow(string op) =>
        op.StartsWith('J') || op is "CALL" or "CALLI" or "RET" or "RET1" or "RET2" or "RETL" or "HALT"
            || op.EndsWith("JLELI") || op.EndsWith("JZB") || op.EndsWith("JZBU");

    private static long Dynamic(Trace t, string seq) =>
        seq.Count(c => c == ' ') == 1 ? t.Pairs.GetValueOrDefault(seq) : t.Triples.GetValueOrDefault(seq);

    private static long StaticOf(Statics s, string seq) =>
        seq.Count(c => c == ' ') == 1 ? s.Pairs.GetValueOrDefault(seq) : s.Triples.GetValueOrDefault(seq);

    /// <summary>The median, over the measured fusions, of the cycles saved a run for each instruction the fusion removes.</summary>
    private static double MedianPerBoundary(Dictionary<(string Op, string Bench), long?> saved, Dictionary<string, Trace> traces, string[] benches)
    {
        var values = new List<double>();
        foreach (var (op, (kind, text)) in Expansions)
        {
            if (kind != "fused" || text == null) continue;
            long runs = 0, cyc = 0;
            foreach (var b in benches)
                if (saved.GetValueOrDefault((op, b)) is long s) { runs += traces[b].Ops.GetValueOrDefault(op); cyc += s; }
            if (runs == 0) continue;
            values.Add((double)cyc / runs / (text.Split('|').Length - 1));
        }
        values.Sort();
        return values.Count == 0 ? 22 : values[values.Count / 2];
    }
}
