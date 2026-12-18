using System.Text;
using Hopper6502.Asm;
using Hopper6502.Emu;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Where the time of `cc NAME` goes on the emulated board: the board is stepped one instruction at
/// a time from the Enter to the prompt after asm, and each instruction's cycles are counted against
/// the program in RAM (cc, cc2, asm: found by its bytes at 0x0B00 each time code starts there) and
/// its method (the program's AssemblyResult.Methods), or against the BIOS routine it is in. BIOS
/// time is also counted against the applet method that called it; BIOS time between programs
/// (an exit, the shell reading the chained line, the next load) is the chain's.
/// </summary>
public sealed class CompileProfile
{
    private sealed class Program
    {
        public required string Name { get; init; }
        public required AssemblyResult Build { get; init; }
        public string[] MethodOf = Array.Empty<string>();
    }

    /// <summary>Cycles per name, in one part of the run.</summary>
    public sealed class Tally
    {
        public long Total;
        public readonly Dictionary<string, long> Items = new(StringComparer.Ordinal);
        public void Add(string name, long cycles)
        {
            Total += cycles;
            Items[name] = Items.GetValueOrDefault(name) + cycles;
        }
        public void Merge(Tally other)
        {
            foreach (var (k, v) in other.Items) Add(k, v);
        }
    }

    /// <summary>One program's run: its own code by method, the BIOS by routine, the BIOS by calling method, and its hottest lines.</summary>
    public sealed class Part
    {
        public required string Name { get; init; }
        public Tally Own { get; } = new();
        public Tally Bios { get; } = new();
        public Tally BiosByCaller { get; } = new();
        public Tally Lines { get; } = new();
        /// <summary>Each file opened (File.StartLoad), in order, with the bytes read from it (File.NextStream).</summary>
        public List<(string Path, long Bytes)> Opens { get; } = new();
    }

    private readonly List<Program> programs = new();
    private readonly string[] biosMethodOf = new string[0x10000];
    private readonly int biosOrigin;
    private readonly AssemblyResult bios;
    private readonly ushort transferL, transferH;

    /// <summary>The parts in the order they ran ("chain to X" holds the BIOS time before X started).</summary>
    public List<Part> Parts { get; } = new();

    /// <summary>The cycles from the Enter's echo to the prompt after the last program.</summary>
    public long Total { get; private set; }

    public CompileProfile()
    {
        bios = Builds.Bios();
        biosOrigin = bios.Origin;
        Fill(biosMethodOf, bios, "BIOS ?");
        transferL = (ushort)bios.Constants["File.TransferLengthL"];
        transferH = (ushort)bios.Constants["File.TransferLengthH"];
        Add("cc", Builds.Applet("C/CC.asm"));
        Add("cc2", Builds.Applet("C/CC2.asm"));
        Add("asm", Builds.Applet("Asm/asm.asm"));
    }

    private void Add(string name, AssemblyResult build)
    {
        var p = new Program { Name = name, Build = build, MethodOf = new string[0x10000] };
        Fill(p.MethodOf, build, name + " ?");
        programs.Add(p);
    }

    private static void Fill(string[] map, AssemblyResult build, string unknown)
    {
        for (int i = 0; i < map.Length; i++) map[i] = unknown;
        foreach (var m in build.Methods.Where(m => m.IsInlined))
            for (int a = m.Address; a < m.Address + m.Size && a < 0x10000; a++) map[a] = m.Name;
        foreach (var m in build.Methods.Where(m => !m.IsInlined))
            for (int a = m.Address; a < m.Address + m.Size && a < 0x10000; a++) map[a] = m.Name;
    }

    private Program? Identify(HopperSbcV2 sbc)
    {
        foreach (var p in programs)
        {
            byte[] image = p.Build.Image;
            int n = Math.Min(image.Length, 512);
            bool same = true;
            for (int i = 0; i < n && same; i++) same = sbc.PeekRam((ushort)(p.Build.Origin + i)) == image[i];
            if (same) return p;
        }
        return null;
    }

    /// <summary>Types the line, steps the board to the prompt after the chain, and tallies.</summary>
    public void Run(BiosMachine m, string line)
    {
        var board = m.Sbc;
        bool prompt = false;
        byte last = 0;
        void OnByte(byte b) { if (last == (byte)'$' && b == (byte)' ') prompt = true; last = b; }
        board.Transmitted += OnByte;
        try
        {
            m.Mark();
            m.Type(line + "\r");
            m.WaitFor("\n", 50_000_000);
            long start = board.Cpu.Cycles;

            Program? current = null;
            Part? part = null;
            var pending = new Tally();          // BIOS time since the applet last ran
            var gap = new Tally();              // BIOS time after a prompt (exit), before the next program
            string caller = "(none)";
            bool inApplet = false;
            long lastPromptCycle = start;
            int startLoad = bios.Methods.First(x => x.Name == "File.StartLoad" && !x.IsInlined).Address;
            int nextStream = bios.Methods.First(x => x.Name == "File.NextStream" && !x.IsInlined).Address;
            bool inNext = false;
            long idleSince = 0;

            while (true)
            {
                ushort pc = board.Cpu.PC;
                bool isBios = pc >= biosOrigin || pc < 0x0B00;     // the BIOS, or its RAM copy of fastPage's loop (0x06C0)
                if (!isBios && !inApplet)
                {
                    // into applet code from the BIOS
                    if (pc == 0x0B00 || current == null)
                    {
                        var p = Identify(board);
                        if (p != null && (p != current || pc == 0x0B00))
                        {
                            var chain = new Part { Name = "chain to " + p.Name };
                            chain.Bios.Merge(gap);
                            chain.Bios.Merge(pending);
                            Parts.Add(chain);
                            gap = new Tally();
                            pending = new Tally();
                            current = p;
                            part = new Part { Name = p.Name };
                            Parts.Add(part);
                        }
                    }
                    if (part != null && pending.Total > 0)
                    {
                        part.Bios.Merge(pending);
                        part.BiosByCaller.Add(caller, pending.Total);
                        pending = new Tally();
                    }
                }
                if (part != null && pc == startLoad)
                {
                    var name = new StringBuilder();
                    int at = board.PeekRam(0x1E) | (board.PeekRam(0x1F) << 8);
                    for (byte ch; (ch = board.PeekRam((ushort)at)) != 0 && name.Length < 80; at++) name.Append((char)ch);
                    part.Opens.Add((name.ToString(), 0));
                }
                if (part != null && pc == nextStream) inNext = true;
                if (inNext && !isBios && part != null && part.Opens.Count > 0)
                {
                    // back from NextStream: File.TransferLength (the bytes read) is in the BIOS's zero page
                    inNext = false;
                    int n = board.PeekRam(transferL) | (board.PeekRam(transferH) << 8);
                    var (path, bytes) = part.Opens[^1];
                    part.Opens[^1] = (path, bytes + n);
                }
                int cycles = board.Step();
                if (isBios)
                {
                    pending.Add(pc < 0x0B00 ? "CompactFlash.fastLoop (RAM)" : biosMethodOf[pc], cycles);
                    inApplet = false;
                }
                else
                {
                    inApplet = true;
                    if (current != null && part != null)
                    {
                        string method = current.MethodOf[pc];
                        caller = method;
                        part.Own.Add(method, cycles);
                        var li = current.Build.LineAt(pc);
                        part.Lines.Add(li == null ? $"{pc:X4}" : $"{Path.GetFileName(li.Path)}:{li.Line}", cycles);
                    }
                }
                if (prompt)
                {
                    prompt = false;
                    lastPromptCycle = board.Cpu.Cycles;
                    gap.Merge(pending);
                    pending = new Tally();
                    idleSince = board.Cpu.Cycles;
                }
                // done when a prompt has been followed by 3M cycles with no program
                if (idleSince != 0 && inApplet) idleSince = 0;
                if (idleSince != 0 && board.Cpu.Cycles - idleSince > 3_000_000 && board.Cpu.Cycles - lastPromptCycle > 3_000_000)
                    break;
                if (board.Cpu.Cycles - start > 20_000_000_000) throw new TimeoutException("no prompt");
            }
            var exit = new Part { Name = "exit after " + (current?.Name ?? "?") };
            exit.Bios.Merge(gap);
            Parts.Add(exit);
            Total = lastPromptCycle - start;
        }
        finally { board.Transmitted -= OnByte; }
    }

    private static string Cyc(long c) => $"{c,12:N0} ({c / (HopperSbcV2.FastClockHz / 1000.0),7:F1} ms)";

    /// <summary>The profile as text: the split by part, then each program's methods, BIOS routines and hottest lines.</summary>
    public string Report(string title, int top = 40)
    {
        var sb = new StringBuilder();
        sb.AppendLine($"## {title}: {Total:N0} cycles, {Total / (double)HopperSbcV2.FastClockHz:F3} s");
        sb.AppendLine();
        sb.AppendLine("| Part | Own code | BIOS | Total | Share |");
        sb.AppendLine("|---|---:|---:|---:|---:|");
        foreach (var p in Parts)
        {
            long t = p.Own.Total + p.Bios.Total;
            sb.AppendLine($"| {p.Name} | {p.Own.Total:N0} | {p.Bios.Total:N0} | {t:N0} | {100.0 * t / Total:F1}% |");
        }
        sb.AppendLine();
        foreach (var p in Parts)
        {
            sb.AppendLine($"### {p.Name}");
            void List(string what, Tally t)
            {
                if (t.Total == 0) return;
                sb.AppendLine($"{what} ({t.Total:N0}):");
                foreach (var (k, v) in t.Items.OrderByDescending(x => x.Value).Take(top))
                    sb.AppendLine($"    {k,-40} {Cyc(v)} {100.0 * v / Total,5:F1}%");
            }
            if (p.Opens.Count > 0)
            {
                sb.AppendLine($"files opened ({p.Opens.Count}, {p.Opens.Sum(o => o.Bytes):N0} bytes read):");
                foreach (var (path, bytes) in p.Opens) sb.AppendLine($"    {path,-40} {bytes,8:N0}");
            }
            List("own code by method", p.Own);
            List("BIOS by routine", p.Bios);
            List("BIOS by calling method", p.BiosByCaller);
            List("hottest lines", p.Lines);
            sb.AppendLine();
        }
        return sb.ToString();
    }
}

/// <summary>
/// Profiles `cc NAME` for the C samples (as Install /bin and Install /usr leave the card, with
/// pre-built units). Runs only when HOPPER6502_PROFILE names a folder: the reports are written
/// there (profile-NAME.md) and to the test output. Steps every instruction, so it is slow.
/// </summary>
public class CompileProfileTests
{
    private readonly ITestOutputHelper log;
    public CompileProfileTests(ITestOutputHelper log) { this.log = log; }

    [Theory]
    [InlineData("hello.c")]
    [InlineData("sieve.c")]
    [InlineData("mandel.c")]
    [InlineData("fmandel.c")]
    [InlineData("snake.c")]
    public void ProfileCc(string sample)
    {
        string? folder = Environment.GetEnvironmentVariable("HOPPER6502_PROFILE");
        if (string.IsNullOrEmpty(folder)) return;
        string name = Path.GetFileNameWithoutExtension(sample);
        string? only = Environment.GetEnvironmentVariable("HOPPER6502_PROFILE_ONLY");     // e.g. "snake"
        if (!string.IsNullOrEmpty(only) && !only.Split(',').Contains(name)) return;
        var c = CcTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample)), null, true);
        var profile = new CompileProfile();
        profile.Run(c, "cc " + name);
        Assert.Contains(name + ": ", c.Output);
        string report = profile.Report("cc " + name);
        log.WriteLine(report);
        Directory.CreateDirectory(folder);
        File.WriteAllText(Path.Combine(folder, $"profile-{name}.md"), report);
    }
}

/// <summary>
/// The .asm cc writes for every C sample and C test program, saved for comparing two versions of
/// cc (a change to cc's speed must not change a byte of it). Runs only when HOPPER6502_CC_OUTPUT
/// names a folder: each NAME.asm, and the program as NAME.bin, is written there.
/// </summary>
public class CompileOutputTests
{
    public static IEnumerable<object[]> Programs() =>
        Directory.GetFiles(TestPaths.Repo(Path.Combine("Applets", "C", "Samples")), "*.c")
            .Concat(Directory.GetFiles(TestPaths.Repo(Path.Combine("tests", "TestData", "C")), "*.c"))
            .Concat(Directory.GetFiles(TestPaths.Repo(Path.Combine("Applets", "C", "Tools")), "*.c"))
            .OrderBy(f => f, StringComparer.Ordinal).Select(f => new object[] { f });

    [Theory]
    [MemberData(nameof(Programs))]
    public void SaveAsm(string cFile)
    {
        string? folder = Environment.GetEnvironmentVariable("HOPPER6502_CC_OUTPUT");
        if (string.IsNullOrEmpty(folder)) return;
        string name = Path.GetFileNameWithoutExtension(cFile).ToLowerInvariant();
        var c = CcTests.Card(cFile, null, true);
        CcTests.Compile(c, name);
        Directory.CreateDirectory(folder);
        byte[] asm;
        try { asm = c.Disk.Read("c/" + name + ".asm"); }
        catch (Exception e) { asm = Encoding.ASCII.GetBytes("no .asm: " + e.Message); }
        File.WriteAllBytes(Path.Combine(folder, name + ".asm"), asm);
        byte[] program;
        try { program = c.Disk.Read("c/" + name); }
        catch (Exception e) { program = Encoding.ASCII.GetBytes("no program: " + e.Message); }
        File.WriteAllBytes(Path.Combine(folder, name + ".bin"), program);
    }
}
