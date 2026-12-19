using System.Text;
using Hopper6502.Asm;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The directory filter (Docs/FileSystem.md): failed lookups on a full card, timed, and checks that
/// the filter never says "not found" for an entry that is there, through saves, renames, moves,
/// deletes, folders, format and reset.
/// </summary>
public class DirFilterTests
{
    private const double V2Hz = HopperSbcV2.FastClockHz;
    private const ushort Filter = 0x0200;      // Buffers.DirFilter: 2048 bits
    private readonly ITestOutputHelper log;

    public DirFilterTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>
    /// A card as Install /bin and Install /usr leave it: every command and tool in /bin, the
    /// sources and units in /usr with each unit's pre-built image beside it.
    /// </summary>
    internal static BiosMachine FullCard()
    {
        var m = new BiosMachine(boot: false);
        foreach (string file in Directory.GetFiles(TestPaths.Repo("Applets/Commands"), "*.asm").OrderBy(f => f, StringComparer.Ordinal))
            m.Disk.Write("bin/" + Path.GetFileNameWithoutExtension(file).ToLowerInvariant(), Builds.Applet("Commands/" + Path.GetFileName(file)).Image, true);
        foreach (var (name, source) in new[] { ("cc", "C/CC.asm"), ("cc2", "C/CC2.asm"), ("vasm", "VM/vasm.asm"), ("vm", "VM/VM.asm"),
                     ("edit", "Editor/edit.asm"), ("receive", "Tools/receive.asm"), ("asm", "Asm/asm.asm"), ("mku", "Asm/mku.asm"), ("int", "Int/int.asm"), ("turbo", "Turbo/turbo.asm") })
            m.Disk.Write("bin/" + name, Builds.Applet(source).Image, true);
        foreach (string folder in new[] { "usr", "usr/src", "usr/src/c", "usr/src/vasm", "usr/src/asm", "usr/src/int",
                     "usr/include", "usr/include/system", "usr/include/interface", "usr/include/c",
                     "usr/lib", "usr/lib/system", "usr/lib/interface", "usr/lib/c" })
            m.Disk.MakeFolder(folder);
        foreach (var (from, extension, to) in new[]
                 {
                     ("Applets/C/Samples", ".c", "usr/src/c"), ("Applets/C/Tools", ".c", "usr/src/c"),
                     ("Applets/VM/Samples", ".vma", "usr/src/vasm"), ("Applets/VM/Tools", ".vma", "usr/src/vasm"),
                     ("Benchmarks", ".asm", "usr/src/asm"), ("Applets/Asm/Samples", ".asm", "usr/src/asm"),
                     ("Applets/Int/Samples", ".int", "usr/src/int"), ("Applets/System", ".asm", "usr/include/system"),
                     ("Interface", ".asm", "usr/include/interface"), ("Applets/C/Runtime", ".asm", "usr/include/c"),
                 })
        {
            foreach (string file in Directory.GetFiles(TestPaths.Repo(from)).Where(f => f.EndsWith(extension, StringComparison.Ordinal)).OrderBy(f => f, StringComparer.Ordinal))
            {
                string name = Path.GetFileName(file).ToLowerInvariant();
                if (name.Length > 15 && name.EndsWith(".asm", StringComparison.Ordinal)) name = name[..^4];
                byte[] data = File.ReadAllBytes(file).Where(b => b != (byte)'\r').ToArray();
                if (name.Length > 15 || data.Length > 0x7FFF) continue;
                m.Disk.Write(to + "/" + name, data, false);
                if (UnitImage.ImagePath("/" + to + "/" + name) is { } imagePath && UnitImage.Build(file, data, UnitImage.ContextFor(file), out _) is { } image)
                    m.Disk.Write(imagePath[1..], image, false);
            }
        }
        m.Boot();
        return m;
    }

    /// <summary>
    /// Calls FileExists (A = FindFile) on a path from a routine at 0xD000, then puts the CPU back
    /// where it was (waiting at the prompt). Returns the cycles from the call to its return.
    /// </summary>
    internal static long Exists(BiosMachine m, string path, out bool found)
    {
        const ushort at = 0xD000, stop = 0xD00F, dispatch = 0xD012, text = 0xD020;
        var code = new byte[]
        {
            0xA9, text & 0xFF, 0x85, 0x1E,          // LDA #<text  STA STR
            0xA9, text >> 8, 0x85, 0x1F,            // LDA #>text  STA STR+1
            0xA9, 0x02,                             // LDA #FindFile
            0xA2, 0x08,                             // LDX #FileExists
            0x20, dispatch & 0xFF, dispatch >> 8,   // JSR dispatch
            0x4C, stop & 0xFF, stop >> 8,           // stop: JMP stop
            0x6C, 0x22, 0x00,                       // dispatch: JMP [BIOSDISPATCH]
        };
        var cpu = m.Sbc.Cpu;
        var (pc, a, x, y, p) = (cpu.PC, cpu.A, cpu.X, cpu.Y, cpu.P);
        m.Sbc.LoadRam(code, at);
        m.Sbc.LoadRam(Encoding.ASCII.GetBytes(path + "\0"), text);
        cpu.PC = at;
        m.Sbc.Breakpoints.Add(stop);
        long start = m.Cycles;
        m.Sbc.Breakpoints.Add(dispatch);
        m.Run(1_000);                               // to the JSR's target
        start = m.Cycles;
        m.Sbc.Breakpoints.Remove(dispatch);
        var result = m.Sbc.RunCycles(200_000_000);
        m.Sbc.Breakpoints.Remove(stop);
        Assert.Equal(Hopper6502.Emu.RunResult.Breakpoint, result);
        long cycles = m.Cycles - start;
        found = (cpu.P & 1) != 0;
        (cpu.PC, cpu.A, cpu.X, cpu.Y, cpu.P) = (pc, a, x, y, p);
        return cycles;
    }

    private static long Measure(BoardConsole m, string line)
    {
        m.Mark();
        m.Type(line + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        m.WaitFor("$ ", 2_000_000_000);
        return m.LastMatchCycle - start;
    }

    private void Report(string what, long cycles, long recorded)
    {
        log.WriteLine($"{what,-48} {cycles,11:N0} cycles {cycles / V2Hz * 1000,7:F1} ms");
        Assert.True(cycles <= recorded * 11 / 10, $"{what}: {cycles} cycles, recorded {recorded}");
    }

    /// <summary>Failed lookups on the full card, the work the filter saves (Docs/FileSystem.md).</summary>
    [Fact]
    public void FailedLookups()
    {
        var m = FullCard();
        log.WriteLine($"{m.Disk.AllEntries().Count} entries, the directory's end {m.Disk.DirEnd}");
        Report("FileExists /usr/src/c/nosuch.c (not there)", Exists(m, "/usr/src/c/nosuch.c", out bool found), Recorded.ExistsMissing);
        Assert.False(found);
        Report("FileExists /usr/src/c/sieve.c (there)", Exists(m, "/usr/src/c/sieve.c", out found), Recorded.ExistsFound);
        Assert.True(found);
        Report("ls -l /bin (full card)", Measure(m, "ls -l /bin"), Recorded.LsFull);
        // a name the filter turns away in / and in /bin: which names pass it by chance (about 2%)
        // moves with every entry added before /usr's folders (their numbers move), so this says so
        const string missing = "nothere";
        int bin = m.Disk.AllEntries().First(e => e.Folder && e.Name == "bin").Entry + 1;
        foreach (int folder in new[] { 0, bin })
        {
            var (first, second) = Bits(missing, folder);
            Assert.False(IsSet(m, first) && IsSet(m, second), $"{missing} passes the filter in folder {folder} by chance: pick another name");
        }
        Report($"{missing} (not a program: three failed lookups)", Measure(m, missing), Recorded.NoSuch);
        m.Command("cd /usr/src/c");
        Report("pwd in /usr/src/c (a program from /bin)", Measure(m, "pwd"), Recorded.PwdElsewhere);
    }

    /// <summary>
    /// The 6502 hash (File.hash): a += byte, b = rotate left (b xor a), c += b, a ^= c, over the
    /// name up to its first zero, then the folder (low, high). The two bits: byte a, bit c and 7;
    /// byte b, bit (c >> 4) and 7.
    /// </summary>
    internal static (int, int) Bits(string name, int folder)
    {
        byte a = 0, b = 0, c = 0;
        void Step(byte x)
        {
            a = (byte)(a + x);
            b = (byte)(b ^ a);
            b = (byte)((b << 1) | (b >> 7));
            c = (byte)(c + b);
            a = (byte)(a ^ c);
        }
        foreach (char ch in name) Step((byte)ch);
        Step((byte)folder);
        Step((byte)(folder >> 8));
        int first = a * 8 + (c & 7);
        int second = b * 8 + ((c >> 4) & 7);
        return (first, second);
    }

    private static bool IsSet(BiosMachine m, int bit) => (m.Sbc.PeekRam((ushort)(Filter + bit / 8)) & (1 << (bit % 8))) != 0;

    /// <summary>The folder number of each entry (its parent: the folder's entry + 1, 0 = the root), from the card.</summary>
    private static int ParentOf(BiosMachine m, int entry)
    {
        int at = (CfDisk.DirSector + entry / 16) * CfDisk.SectorSize + (entry % 16) * 32;
        return m.Sbc.Card.Image[at + 17] | m.Sbc.Card.Image[at + 18] << 8;
    }

    /// <summary>Every entry on the card has both its bits set, and FileExists finds every file and folder.</summary>
    private void CheckEveryEntry(BiosMachine m, string when)
    {
        var entries = m.Disk.AllEntries();
        foreach (var e in entries)
        {
            var (first, second) = Bits(e.Name, ParentOf(m, e.Entry));
            Assert.True(IsSet(m, first) && IsSet(m, second), $"{when}: {e.Path} has no bits in the filter");
        }
        foreach (var e in entries.Where((e, i) => i % 7 == 0 || e.Folder))
        {
            Exists(m, e.Path, out bool found);
            Assert.True(found, $"{when}: FileExists {e.Path} says not found");
        }
        log.WriteLine($"{when}: {entries.Count} entries checked");
    }

    /// <summary>
    /// The filter's false positive rate on the full card: each name in every other folder, each
    /// name with ".u" added, as asm and the shell look them up.
    /// </summary>
    [Fact]
    public void FalsePositiveRate()
    {
        var m = FullCard();
        var entries = m.Disk.AllEntries();
        var there = new HashSet<(string, int)>(entries.Select(e => (e.Name, ParentOf(m, e.Entry))));
        var folders = new[] { 0 }.Concat(entries.Where(e => e.Folder).Select(e => e.Entry + 1)).ToList();
        var misses = entries.SelectMany(e => folders.Select(f => (e.Name, f)).Append((e.Name + ".u", ParentOf(m, e.Entry))))
            .Where(q => q.Item1.Length <= 15 && !there.Contains(q)).Distinct().ToList();
        int passed = misses.Count(q => { var (a, b) = Bits(q.Item1, q.Item2); return IsSet(m, a) && IsSet(m, b); });
        int bits = Enumerable.Range(0, 2048).Count(b => IsSet(m, b));
        log.WriteLine($"{entries.Count} entries, {bits} of 2048 bits set; {passed} of {misses.Count} missing names pass the filter ({100.0 * passed / misses.Count:F2}%)");
        Assert.True(passed * 100 < misses.Count * 3, "more than 3% false positives");
    }

    /// <summary>
    /// The filter never says "not found" for an entry that is there: on the full card after boot,
    /// then after saves, renames within and across folders, new folders, deletes, a reset and a format.
    /// </summary>
    [Fact]
    public void NeverHidesAnEntry()
    {
        var m = FullCard();
        CheckEveryEntry(m, "boot");
        m.Command("mkdir /tmp");
        m.Command("mkdir /tmp/a");
        m.Command("cp /usr/src/c/sieve.c /tmp/a/s1.c");
        m.Command("cp /usr/src/c/sieve.c /tmp/s2.c");
        m.Command("mv /tmp/s2.c /tmp/a/moved.c");
        m.Command("mv /tmp/a/s1.c /tmp/a/renamed.c");
        m.Command("mv /usr/src/c/hello.c /hello.c");
        m.Command("cd /tmp/a");
        m.Command("cp renamed.c here.c");
        m.Command("rm /usr/src/c/sieve.c");
        m.Command("cp /tmp/a/here.c /usr/src/c/sieve.c");
        m.Command("rm /tmp/a/here.c");
        CheckEveryEntry(m, "after saves, renames, moves and deletes");
        foreach (string name in new[] { "hello.c", "tmp", "renamed.c", "moved.c", "here.c" })
            log.WriteLine($"{name}: {m.Disk.AllEntries().Where(e => e.Name == name).Select(e => e.Path).FirstOrDefault() ?? "(none)"}");
        Assert.Contains(m.Disk.AllEntries(), e => e.Path == "/tmp/a/moved.c");
        Assert.Contains(m.Disk.AllEntries(), e => e.Path == "/hello.c");
        Assert.DoesNotContain(m.Disk.AllEntries(), e => e.Path == "/tmp/a/here.c");
        m.Boot();
        CheckEveryEntry(m, "after a reset");
        m.Command("cd /");
        m.Type("format\r");
        m.WaitFor("format disk (y/n)? ");
        m.Type("y");
        m.WaitFor("$ ", 4_000_000_000);
        Exists(m, "/bin", out bool bin);
        Assert.True(bin);
        Exists(m, "/usr", out bool usr);
        Assert.False(usr);
        CheckEveryEntry(m, "after format");
        m.Disk.Check();
    }

    /// <summary>The figures recorded in Docs/FileSystem.md.</summary>
    internal static class Recorded
    {
        public const long ExistsMissing = 103_349;
        public const long ExistsFound = 149_113;
        public const long LsFull = 1_231_491;
        public const long NoSuch = 42_527;
        public const long PwdElsewhere = 77_132;
    }
}
