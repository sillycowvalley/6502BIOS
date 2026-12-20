using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// folio, the Folio language at the board's prompt (Applets/Folio/Docs/Folio.md), on the emulated
/// v2 board: sessions typed at its "> " and ". " prompts, the messages it prints, and the image
/// it saves, which vm runs.
/// </summary>
public class FolioTests
{
    private readonly ITestOutputHelper log;

    public FolioTests(ITestOutputHelper log) { this.log = log; }

    /// <summary>A board with folio and vm in /bin.</summary>
    private static BiosMachine Board()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/folio", Builds.Applet("Folio/folio.asm").Image, true);
        m.Disk.Write("bin/vm", Builds.Applet("VM/VM.asm").Image, true);
        m.Boot();
        return m;
    }

    /// <summary>Types a line at a folio prompt; returns what it printed before the next prompt, without the echo and the prompt.</summary>
    private string Line(BiosMachine m, string line, string prompt = "> ", long maxCycles = 200_000_000)
    {
        m.Mark();
        m.Type(line + "\r");
        m.WaitFor("\n", maxCycles);
        string text = m.WaitFor(prompt, maxCycles).Replace("\r", "");
        text = text[..^prompt.Length];
        log.WriteLine($"{line}\n{text}");
        return text;
    }

    /// <summary>Leaves folio: the shell's prompt follows at once.</summary>
    private void Quit(BiosMachine m) => Assert.Matches(@"^/\S* $", Line(m, "quit", "$ "));

    /// <summary>Starts folio on an image and returns its first line.</summary>
    private string Start(BiosMachine m, string name)
    {
        m.Mark();
        m.Type("folio " + name + "\r");
        m.WaitFor("\n");
        string text = m.WaitFor("> ", 400_000_000).Replace("\r", "")[..^2];
        log.WriteLine(text);
        return text;
    }

    /// <summary>Types the lines of a definition; returns what folio printed after the last.</summary>
    private string Define(BiosMachine m, params string[] lines)
    {
        for (int i = 0; i < lines.Length - 1; i++) Assert.Equal("", Line(m, lines[i], ". "));
        return Line(m, lines[^1]);
    }


    /// <summary>The demo image: a global, a function with an argument and a value, and main.</summary>
    private void DefineDemo(BiosMachine m)
    {
        Assert.Equal("folio: demo, 0 functions\n", Start(m, "demo"));
        Assert.Equal("", Line(m, "var total : word"));
        Assert.Matches(@"^square: \d+ bytes\n$", Define(m, "def square(n : word) : word", "  return n * n", "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m,
            "def main",
            "  var i : word",
            "  i := 7",
            "  total := square(i) + 1",
            "  total += 1",
            "  print \"square \", i, \" = \", square(i), \"\\n\"",
            "  print \"total \", total, char 33, \"\\n\"",
            "end"));
    }

    [Fact]
    public void ASessionDefinesRunsAndComesBack()
    {
        var m = Board();
        DefineDemo(m);
        Assert.Equal("square 7 = 49\ntotal 51!\nfolio: demo, 2 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        // the image is a VM program: the shell runs it through vm
        Assert.Equal("square 7 = 49\ntotal 51!\n", m.Command("demo").Replace("\r", ""));
        m.Disk.Check();
    }

    [Fact]
    public void TheImageKeepsItsFunctionsAndARedefinitionReplacesOne()
    {
        var m = Board();
        DefineDemo(m);
        Quit(m);
        Assert.Equal("folio: demo, 2 functions\n", Start(m, "demo"));
        Assert.Equal("def square(n : word) : word\n  return n * n\nend\n", Line(m, "list square"));
        Assert.Equal("var total : word\ndef square(n : word) : word\ndef main\n", Line(m, "list"));
        Assert.Equal("square 7 = 49\ntotal 51!\nfolio: demo, 2 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Assert.Matches(@"^square: \d+ bytes\n$", Define(m, "def square(n : word) : word", "  return n * n * 2", "end"));
        Assert.Equal("folio: demo, 2 functions\n", Line(m, "run", "> ", 2_000_000_000)[^25..]);
        Quit(m);
        Assert.Equal("square 7 = 98\ntotal 100!\n", m.Command("demo").Replace("\r", ""));
        m.Disk.Check();
    }

    /// <summary>A function's code, from the image vm runs, is what a hand writer would write.</summary>
    [Fact]
    public void TheCodeIsWhatAHandWriterWouldWrite()
    {
        var m = Board();
        Assert.Equal("folio: code, 0 functions\n", Start(m, "code"));
        Assert.Equal("", Line(m, "var g : word"));
        Assert.Equal("f: 29 bytes\n", Define(m,
            "def f(a : byte, b : word) : word",
            "  var t : word",
            "  t := b",
            "  t += 1",
            "  g := a * 3 + t",
            "  return g / 2",
            "end"));
        Quit(m);
        byte[] image = m.Disk.Read("code");
        Assert.Equal("VMB", System.Text.Encoding.ASCII.GetString(image, 0, 3));
        Assert.Equal(2, image[3]);                          // the start and f
        Assert.Equal(0, image[4] | image[5] << 8);           // no data
        Assert.Equal(5, image[6] | image[7] << 8);           // the start: ENTER 5 (f's value and arguments), CALL f, HALT
        Assert.Equal(29, image[8] | image[9] << 8);
        Assert.Equal(new byte[] { 0x90, 5, 0x88, 4, 0x02 }, image[10..15]);
        Assert.Equal(new byte[]
        {
            0x90, 2,                    // ENTER 2       t
            0x66, 6, 0x6C, 0,           // PUSHLW 6, POPLW 0              t := b
            0x32, 0,                    // INCLW 0                        t += 1
            0x64, 7, 0x06, 0xD6, 3,     // PUSHLB 7, PUSHB0, MULIB 3      a * 3
            0x66, 0, 0x2A, 0x76, 0,     // PUSHLW 0, ADDW, POPGW 0        + t, g :=
            0x72, 0, 0x0A, 2, 0, 0xB2,  // PUSHGW 0, PUSHW 2, DIVW        g / 2
            0x6C, 9,                    // POPLW 9                        return (the word above a and b)
            0x1C, 0x92, 0x8A,           // DROPW, LEAVE, RET
        }, image[15..44]);
        Assert.Equal("FOL", System.Text.Encoding.ASCII.GetString(image, 44, 3));
        m.Disk.Check();
    }

    [Fact]
    public void ExpressionsHavePrecedenceAndIntIsSigned()
    {
        var m = Board();
        Start(m, "sums");
        Assert.Equal("", Line(m, "var n : int"));
        Assert.Matches(@"^show: \d+ bytes\n$", Define(m, "def show(a : int, b : int)", "  print a, \" \", b, \"\\n\"", "end"));
        Assert.Matches(@"^half: \d+ bytes\n$", Define(m, "def half(c : byte) : byte", "  return c / 2 ; a comment", "end"));
        Assert.Matches(@"^consts: \d+ bytes\n$", Define(m,
            "def consts",
            "  print 2 + 3 * 4, \" \", (2 + 3) * 4, \" \", 100 / 7, \" \", 100 % 7, \" \", 10 - 2 - 3, \"\\n\"",
            "end"));
        Assert.Matches(@"^signed: \d+ bytes\n$", Define(m,
            "def signed",
            "  n := -7",
            "  print n / 2, \" \", n % 2, \" \", n * 3, \" \", -n, \" \", 1 - n, \"\\n\"",
            "end"));
        Assert.Matches(@"^add: \d+ bytes\n$", Define(m, "def add(a : word, b : byte) : word", "  return a + b", "end"));
        Assert.Matches(@"^nest: \d+ bytes\n$", Define(m, "def nest", "  print add(add(1, 2), 3), char ' ', add(1000, 255), \"\\n\"", "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m,
            "def main",
            "  var k : byte",
            "  consts()",
            "  signed()",
            "  nest",
            "  print char 'A', char 'a' + 1, '0', char '\\n'",
            "  show(1 - 2, 300 / 3)",
            "  k := 254",
            "  k += 1",
            "  k += 1",
            "  print k, \" \", half(201), \" \", 0x10 * 0x10, \"\\n\"",
            "end"));
        Assert.Equal("14 20 14 2 5\n-3 -1 -21 7 8\n6 1255\nAb48\n-1 100\n0 100 256\nfolio: sums, 7 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
    }

    [Fact]
    public void ErrorsNameTheirLineAndKeepWhatWasThere()
    {
        var m = Board();
        Start(m, "errs");
        Assert.Equal("", Line(m, "var x : word"));
        Assert.Equal("name taken: x\n", Line(m, "var x : byte"));
        Assert.Equal("did not expect word\n", Line(m, "var y word"));
        Assert.Equal("bad, line 3: did not expect the end of the line\n", Define(m, "def bad", "  x := 1", "  x := (1 + ", "end"));
        Assert.Equal("bad, line 2: no such name: y\n", Define(m, "def bad", "  y := 1", "end"));
        Assert.Matches(@"^two: \d+ bytes\n$", Define(m, "def two(a : word, b : word) : word", "  return a + b", "end"));
        Assert.Equal("bad, line 2: wrong number of arguments for two\n", Define(m, "def bad", "  x := two(1)", "end"));
        Assert.Equal("main, line 2: gives no value: main\n", Define(m, "def main", "  x := main()", "end"));
        Assert.Equal("no such name: bad\n", Line(m, "list bad"));
        Assert.Equal("no such name: frobnicate\n", Line(m, "frobnicate"));   // a statement
        m.Mark();                                               // Ctrl+C drops a function being typed
        m.Type("def gone\r");
        m.WaitFor(". ");
        m.Type("\x03");
        m.WaitFor("> ");
        Assert.Equal("var x : word\ndef two(a : word, b : word) : word\n", Line(m, "list"));
        Quit(m);
    }

    /// <summary>A function over a page is refused by name; a redefinition that is too big keeps the one there.</summary>
    [Fact]
    public void AFunctionTooBigForItsPageIsRefused()
    {
        var m = Board();
        Start(m, "big");
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  print \"small\\n\"", "end"));
        var lines = new List<string> { "def main" };
        for (int i = 0; i < 12; i++) lines.Add("  print \"0123456789\", " + i);
        lines.Add("end");
        Assert.Equal("main: 300 bytes, too big for a page\n", Define(m, lines.ToArray()));
        Assert.Equal("def main\n  print \"small\\n\"\nend\n", Line(m, "list main"));
        Assert.Equal("small\nfolio: big, 1 function\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    [Fact]
    public void FolioNeedsAName()
    {
        var m = Board();
        Assert.Equal("usage: folio name\n", m.Command("folio").Replace("\r", ""));
    }

    /// <summary>
    /// Types a sample (Applets/Folio/Samples) into folio line by line, as at the board: "> " at
    /// the prompt, ". " in a def, "name: N bytes" after its end. Returns the sizes printed.
    /// </summary>
    private string TypeSample(BiosMachine m, string file)
    {
        var sizes = new System.Text.StringBuilder();
        int depth = 0;
        foreach (string raw in File.ReadAllLines(TestPaths.Repo("Applets/Folio/Samples/" + file)))
        {
            string line = raw.TrimEnd();
            string first = line.TrimStart().Split(' ')[0];
            bool closesDef = false;
            if (depth == 0 && first is "def" or "task") depth = 1;
            else if (depth > 0 && first is "if" or "for" or "while" or "repeat" or "forever") depth++;
            else if (depth > 0 && first == "end") closesDef = --depth == 0;
            string text = Line(m, line, depth > 0 ? ". " : "> ", 2_000_000_000);
            if (closesDef)
            {
                Assert.Matches(@"^\w+: \d+ bytes\n$", text);
                sizes.Append(text);
            }
            else Assert.Equal("", text);
        }
        return sizes.ToString();
    }

    /// <summary>
    /// A benchmark in Folio: typed in, then run from the shell by its name (vm runs the image).
    /// Its cycles, from the Enter to the next prompt as SameWorkTests measures them, must be
    /// within 10% of the hand-written .vma version's.
    /// </summary>
    private string Benchmark(string file, string name, long vmRecorded, long asmRecorded)
    {
        var m = Board();
        Start(m, name);
        string sizes = TypeSample(m, file);
        Quit(m);
        m.Mark();
        m.Type(name + "\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        string text = BoardConsole.BeforePrompt(m.WaitFor("$ ", 20_000_000_000)).Replace("\r", "");
        long cycles = m.LastMatchCycle - start;
        log.WriteLine(sizes);
        log.WriteLine($"{name} (Folio): {cycles:N0} cycles, {(double)cycles / vmRecorded:F2} x the .vma, {(double)cycles / asmRecorded:F2} x asm");
        Assert.True(cycles <= vmRecorded * 11 / 10, $"{name}: {cycles} cycles, the .vma {vmRecorded}");
        m.Disk.Check();
        return text;
    }

    [Fact]
    public void SieveInFolio() =>
        Assert.Equal("10 iterations\n\n1899 primes\n", Benchmark("Sieve.fol", "sieve", SameWorkTests.Recorded.SieveVm, SameWorkTests.Recorded.SieveAsm));

    [Fact]
    public void FiboInFolio() =>
        Assert.Equal("Fibo (16) = 987\n", Benchmark("Fibo.fol", "fibo", SameWorkTests.Recorded.FiboVm, SameWorkTests.Recorded.FiboAsm));

    [Fact]
    public void MandelbrotInFolio() =>
        Assert.Equal(RegularBenchmarkTests.MandelbrotPicture(), Benchmark("Mandel.fol", "mandel", SameWorkTests.Recorded.MandelbrotVm, SameWorkTests.Recorded.MandelbrotAsm));

    [Fact]
    public void InterfaceAgeInFolio() =>
        Assert.Equal("Starting:\n" + RegularBenchmarkTests.CruncherNumbers() + "\x07\nFinished.\n",
            Benchmark("Crunch.fol", "crunch", SameWorkTests.Recorded.CrunchVm, SameWorkTests.Recorded.CrunchAsm));

    /// <summary>A for over local pointers is what Sieve.vma has by hand: BGTLF, WRITEBL, NEXTLW.</summary>
    [Fact]
    public void LoopsUseTheFusedForms()
    {
        var m = Board();
        Start(m, "fused");
        Assert.Equal("zero: 20 bytes\n", Define(m,
            "def zero(first : ptr, last : ptr)",
            "  var p : ptr",
            "  for p in first .. last",
            "    [p] := 0",
            "  end",
            "end"));
        Quit(m);
        byte[] image = m.Disk.Read("fused");
        Assert.Equal(new byte[]
        {
            0x90, 2,                    // ENTER 2       p
            0x66, 8, 0x6C, 0,           // PUSHLW 8, POPLW 0              p := first
            0xD4, 0, 6, 7,              // BGTLF 0 6 end                  none when p > last
            0xCE, 0, 0,                 // WRITEBL 0 0                    [p] := 0
            0xF2, 0, 6, 7,              // NEXTLW 0 6 top                 p++, while p <= last
            0x1C, 0x92, 0x8A,           // DROPW, LEAVE, RET
        }, image[15..35]);
        m.Disk.Check();
    }

    [Fact]
    public void ConditionsLoopsAndPointers()
    {
        var m = Board();
        Start(m, "flow");
        Assert.Equal("", Line(m, "var g : int"));
        Assert.Equal("", Line(m, "var gp : ptr"));
        Assert.Matches(@"^conds: \d+ bytes\n$", Define(m,
            "def conds",
            "  var i : int",
            "  var b : byte",
            "  var c : char",
            "  var w : word",
            "  i := -5",
            "  w := 65535",
            "  if i < 0 then",
            "    print \"neg \"",
            "  else",
            "    print \"pos \"",
            "  end",
            "  if w > 1 and not i >= 0 then",
            "    print \"big \"",
            "  end",
            "  if i = -5 or w = 0 then",
            "    print \"or \"",
            "  end",
            "  c := -1",
            "  if c < 0 then",
            "    print c, \" \"",
            "  end",
            "  b := 200",
            "  if b > 100 then",
            "    print b, \" \"",
            "  end",
            "end"));
        Assert.Matches(@"^loops: \d+ bytes\n$", Define(m,
            "def loops",
            "  var i, j : int",
            "  var b : byte",
            "  var w : word",
            "  j := 0",
            "  while j < 100",
            "    j += 7",
            "    if j > 30 then",
            "      break",
            "    end",
            "  end",
            "  print j, \" \"",
            "  w := 0",
            "  i := 3",
            "  repeat i",
            "    w += 2",
            "  end",
            "  print w, \" \"",
            "  for i in 10 .. 1",
            "    print \"never\"",
            "  end",
            "  for g in -2 .. 2",
            "    print g",
            "  end",
            "  print \" \"",
            "  for b in 250 .. 253 by 2",
            "    print b, \",\"",
            "  end",
            "  print \"\\n\"",
            "end"));
        Assert.Matches(@"^nested: \d+ bytes\n$", Define(m,
            "def nested",
            "  var i, k : word",
            "  i := 0",
            "  forever",
            "    i += 1",
            "    for k in 1 .. 3",
            "      if k = 2 then",
            "        break",
            "      end",
            "    end",
            "    if i = 3 then",
            "      break",
            "    end",
            "  end",
            "  print i, k, \"\\n\"",
            "end"));
        Assert.Matches(@"^ptrs: \d+ bytes\n$", Define(m,
            "def ptrs",
            "  var p, q : ptr",
            "  var n : word",
            "  p := alloc 10",
            "  q := p",
            "  for n in 0 .. 9",
            "    [q] := 'a' + n",
            "    q += 1",
            "  end",
            "  gp := p + 9",
            "  [gp] := 'Z'",
            "  q := p",
            "  repeat 10",
            "    print char [q]",
            "    q += 1",
            "  end",
            "  print char [p + 1], \"\\n\"",
            "  free p",
            "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  conds()", "  loops()", "  nested()", "  ptrs()", "end"));
        Assert.Equal("neg big or -1 200 35 6 -2-1012 250,252,\n32\nabcdefghiZb\nfolio: flow, 5 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Assert.Equal("bad, line 2: did not expect break\n", Define(m, "def bad", "  break", "end"));
        Assert.Equal("bad, line 4: did not expect else\n", Define(m, "def bad", "  if 1 then", "  else", "  else", "  end", "end"));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>
    /// Samples/Tasks.fol, three tasks at once, typed in and run: pin 0 on and off each half second,
    /// every key echoed, the count every 5 seconds; Ctrl+C ends it and folio comes back.
    /// </summary>
    [Fact]
    public void ThreeTasksAtOnce()
    {
        var m = Board();
        Start(m, "tasks");
        string sizes = TypeSample(m, "Tasks.fol");
        log.WriteLine(sizes);
        var port = m.Sbc.Via.A;
        var levels = new List<(int Level, long Cycle)>();
        port.Changed += () =>
        {
            int level = (port.Direction & 1) != 0 ? port.Output & 1 : -1;
            if (level >= 0 && (levels.Count == 0 || levels[^1].Level != level)) levels.Add((level, m.Cycles));
        };
        m.Mark();
        m.Type("run\r");
        m.WaitFor("\n", 50_000_000);
        m.Run(HopperSbcV2.FastClockHz);                 // a second
        m.Type("ab");
        Assert.Equal("ab\n2 keys\n", m.WaitFor(" keys\n", HopperSbcV2.FastClockHz * 5).Replace("\r", ""));
        Assert.True(levels.Count >= 8, $"{levels.Count} changes of pin 0");
        for (int i = 2; i < 8; i++)
        {
            double seconds = (levels[i].Cycle - levels[i - 1].Cycle) / (double)HopperSbcV2.FastClockHz;
            Assert.InRange(seconds, 0.499, 0.502);
        }
        Assert.Equal(new[] { 0, 1, 0, 1 }, levels.Select(l => l.Level).Take(4).ToArray());
        m.Type("\x03");                                 // Ctrl+C ends it, and folio comes back
        Assert.EndsWith("folio: tasks, 4 functions\n", m.WaitFor("> ", 50_000_000).Replace("\r", "")[..^2]);
        Quit(m);
        m.Disk.Check();
    }

    [Fact]
    public void TasksFollowTheirRules()
    {
        var m = Board();
        Start(m, "rules");
        Assert.Equal("f, line 2: only in a task\n", Define(m, "def f", "  wait 10 ms", "end"));
        Assert.Equal("f, line 2: only in a task\n", Define(m, "def f", "  yield", "end"));
        Assert.Matches(@"^t1: \d+ bytes\n$", Define(m, "task t1", "  var c : byte", "  for c in 1 .. 3", "    yield", "  end", "end"));
        Assert.Equal("f, line 2: a task, not a function: t1\n", Define(m, "def f", "  t1()", "end"));
        Assert.Equal("f, line 2: a task, not a function: t1\n", Define(m, "def f", "  print t1", "end"));
        Assert.Matches(@"^g: \d+ bytes\n$", Define(m, "def g", "end"));
        Assert.Equal("f, line 2: not a task: g\n", Define(m, "def f", "  start g", "end"));
        Assert.Equal("t2, line 1: a task takes no arguments and has no type\n", Define(m, "task t2(a : byte)", "end"));
        Assert.Equal("line 1: name taken: g\n", Define(m, "task g", "end"));
        for (int i = 2; i <= 7; i++) Assert.Matches(@"^t\d: \d+ bytes\n$", Define(m, $"task t{i}", "  var c : word", "  repeat 2", "    yield", "  end", "end"));
        Assert.Equal("line 1: too many tasks\n", Define(m, "task t8", "end"));
        Quit(m);
    }

    /// <summary>Tasks keep their variables (and their loops' hidden ones) in the globals page, each its own.</summary>
    [Fact]
    public void TasksKeepTheirVariablesInTheGlobalsPage()
    {
        var m = Board();
        Start(m, "vars");
        Assert.Equal("", Line(m, "var done : byte"));
        Assert.Matches(@"^a: \d+ bytes\n$", Define(m, "task a", "  var c : word", "  for c in 1 .. 3", "    print \"a\", c, \" \"", "    yield", "  end", "  done += 1", "end"));
        Assert.Matches(@"^b: \d+ bytes\n$", Define(m, "task b", "  var c : word", "  c := 10", "  repeat 3", "    print \"b\", c, \" \"", "    c += 1", "    yield", "  end", "  done += 1", "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  start a", "  start b", "end"));
        Assert.Equal("a1 b10 a2 b11 a3 b12 folio: vars, 3 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>A board with folio, vm and edit in /bin and the samples in /usr/src/folio, as Install /bin and /usr leave it.</summary>
    private static BiosMachine UsrBoard(params (string Name, string Text)[] more)
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/folio", Builds.Applet("Folio/folio.asm").Image, true);
        m.Disk.Write("bin/vm", Builds.Applet("VM/VM.asm").Image, true);
        m.Disk.Write("bin/vmd", Builds.Applet("VM/vmd.asm").Image, true);
        m.Disk.Write("bin/edit", Builds.Applet("Editor/edit.asm").Image, true);
        foreach (string folder in new[] { "usr", "usr/src", "usr/src/folio" }) m.Disk.MakeFolder(folder);
        foreach (string file in Directory.GetFiles(TestPaths.Repo("Applets/Folio/Samples"), "*.fol"))
            m.Disk.Write("usr/src/folio/" + Path.GetFileName(file).ToLowerInvariant(), File.ReadAllBytes(file).Where(b => b != '\r').ToArray(), false);
        foreach (var (name, text) in more) m.Disk.Write("usr/src/folio/" + name, System.Text.Encoding.ASCII.GetBytes(text), false);
        m.Boot();
        m.Command("cd /usr/src/folio");
        return m;
    }

    /// <summary>load compiles every def and task of a sample, each reported; the program then runs as typed in.</summary>
    [Theory]
    [InlineData("sieve", "main: 157 bytes\n", "10 iterations\n\n1899 primes\n")]
    [InlineData("fibo", "sum: var\nfibo: 35 bytes\nmain: 40 bytes\n", "Fibo (16) = 987\n")]
    [InlineData("crunch", "main: 124 bytes\n", null)]
    [InlineData("mandel", "main: 208 bytes\n", null)]
    public void LoadCompilesASample(string name, string sizes, string? output)
    {
        var m = UsrBoard();
        Start(m, name);
        Assert.Equal(sizes, Line(m, $"load {name}.fol", "> ", 2_000_000_000));
        string expected = output ?? (name == "crunch"
            ? "Starting:\n" + RegularBenchmarkTests.CruncherNumbers() + "\x07\nFinished.\n"
            : RegularBenchmarkTests.MandelbrotPicture());
        int functions = sizes.Split('\n').Count(l => l.EndsWith(" bytes"));
        Assert.Equal(expected + $"folio: {name}, {functions} function{(functions == 1 ? "" : "s")}\n",
            Line(m, "run", "> ", 4_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>
    /// load of a file that is not text (here the image itself: "folio mandel" made it, and
    /// "load mandel" names it, not mandel.fol) reads it to its first 0 byte, says what it could
    /// not take, and comes back to the prompt. It used to stop at the 0 without moving past it,
    /// forever.
    /// </summary>
    [Fact]
    public void LoadOfTheImageComesBack()
    {
        var m = UsrBoard();
        Assert.Equal("folio: mandel, 0 functions\n", Start(m, "mandel"));
        Assert.Equal("did not expect VMB\n", Line(m, "load mandel", "> ", 50_000_000));
        Assert.Equal("main: 208 bytes\n", Line(m, "load mandel.fol", "> ", 2_000_000_000));
        Quit(m);
        Assert.Equal("folio: mandel, 1 function\n", Start(m, "mandel"));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>
    /// How long load takes for each sample, from the Enter to the next prompt: the figures in
    /// Folio.md (Compile speed), within 10%.
    /// </summary>
    [Theory]
    [InlineData("sieve", 394_746)]
    [InlineData("fibo", 241_330)]
    [InlineData("mandel", 516_609)]
    [InlineData("crunch", 353_813)]
    [InlineData("tasks", 422_593)]
    public void LoadIsQuick(string name, long recorded)
    {
        var m = UsrBoard();
        Start(m, name);
        m.Mark();
        m.Type($"load {name}.fol\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        m.WaitFor("> ", 2_000_000_000);
        long cycles = m.LastMatchCycle - start;
        log.WriteLine($"load {name}.fol: {cycles:N0} cycles, {cycles / 14_745.6:F1} ms");
        Assert.True(cycles <= recorded * 11 / 10, $"load {name}.fol: {cycles} cycles, recorded {recorded}");
        Quit(m);
    }

    /// <summary>run saves the image only when a change is not in it yet: every change is saved as it is made.</summary>
    [Fact]
    public void RunSavesOnlyWhatIsNotSaved()
    {
        var m = Board();
        Start(m, "quick");
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  print \"x\\n\"", "end"));
        m.Mark();
        m.Type("run\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        m.WaitFor("x\n", 400_000_000);
        long cycles = m.LastMatchCycle - start;
        log.WriteLine($"run to its output: {cycles:N0} cycles");
        Assert.True(cycles <= 163_950 * 11 / 10, $"run: {cycles} cycles, recorded 163950");
        Assert.EndsWith("folio: quick, 1 function\n", m.WaitFor("> ", 400_000_000).Replace("\r", "")[..^2]);
        Quit(m);
        Assert.Equal("x\n", m.Command("quick").Replace("\r", ""));
        m.Disk.Check();
    }

    /// <summary>A load file's lines: CR LF ends, tabs, a line over 127 characters cut, no new line at the end.</summary>
    [Fact]
    public void LoadTakesAnyLineEnds()
    {
        var m = UsrBoard(("ends.fol", "; " + new string('-', 140) + "\r\ndef main\r\n\tprint \"a\\tb\", 1 + 2\r\n\tprint \"\\n\"\r\nend"));
        Start(m, "ends");
        Assert.Matches(@"^main: \d+ bytes\n$", Line(m, "load ends.fol", "> ", 2_000_000_000));
        Assert.Equal("def main\n print \"a\\tb\", 1 + 2\n print \"\\n\"\nend\n", Line(m, "list main"));
        Assert.Equal("a\tb3\nfolio: ends, 1 function\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    [Fact]
    public void LoadReportsEachAndGoesOnAfterAnError()
    {
        var m = UsrBoard(("bad.fol",
            "; two good, one bad, one with no end; vars: one good, two bad, two good\nvar n : word\nvar p, q : bogus\nvar n : byte\nvar i, j : byte\ndef a\n  x := 1\nend\n\ndef b\n  n := 2\nend\ntask t\n  yield\nend\ndef c\n  print 1\n"));
        Start(m, "mix");
        Assert.Equal("n: var\np, line 1: did not expect bogus\nn, line 1: name taken: n\ni: var\nj: var\na, line 2: no such name: x\nb: 9 bytes\nt: 2 bytes\nmissing end\n", Line(m, "load bad.fol", "> ", 2_000_000_000));
        Assert.Equal("var n : word\nvar i : byte\nvar j : byte\ndef b\ntask t\n", Line(m, "list"));
        Assert.Equal("no such file: none.fol\n", Line(m, "load none.fol"));
        Assert.Equal("tasks.fol", m.Disk.AllFiles().Select(f => f.Path).Where(p => p.EndsWith("tasks.fol")).Select(Path.GetFileName).Single());
        Assert.Equal("presses: var\nblink: 29 bytes\necho: 20 bytes\ncounter: 29 bytes\nmain: 13 bytes\n", Line(m, "load tasks.fol", "> ", 2_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>
    /// edit opens a function in EDIT (through folio.tmp) and folio takes it back when EDIT ends:
    /// a change is compiled, no change is said, a new name starts as "def name" and "end".
    /// </summary>
    [Fact]
    public void EditOpensAFunctionInEditAndTakesItBack()
    {
        var m = UsrBoard();
        Start(m, "demo");
        Assert.Matches(@"^square: \d+ bytes\n$", Define(m, "def square(n : word) : word", "  return n * n", "end"));
        // change it: the end of its second line gets " * 2"
        EditKeys(m, "edit square", "\x1B[B" + "\x11" + "D" + " * 2" + "\x0B" + "D");
        string back = m.WaitFor("> ", 2_000_000_000).Replace("\r", "");
        Assert.EndsWith("folio: demo, 1 function\nsquare: 11 bytes\n> ", back);
        Assert.Equal("def square(n : word) : word\n  return n * n * 2\nend\n", Line(m, "list square"));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.EndsWith("folio.tmp"));
        // leave EDIT without saving: no change
        EditKeys(m, "edit square", "\x0B" + "Q");
        Assert.EndsWith("square: no change\n> ", m.WaitFor("> ", 2_000_000_000).Replace("\r", ""));
        // a new name: its skeleton, a line added
        EditKeys(m, "edit hello", "\x11" + "D" + "\r  print \"hi\\n\"" + "\x0B" + "D");
        Assert.EndsWith("folio: demo, 1 function\nhello: 14 bytes\n> ", m.WaitFor("> ", 2_000_000_000).Replace("\r", ""));
        Assert.Equal("def hello\n  print \"hi\\n\"\nend\n", Line(m, "list hello"));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.EndsWith("folio.tmp"));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>The code of the image's n-th page (0 the start; no globals).</summary>
    private static byte[] CodeOf(byte[] image, int n)
    {
        int at = 6 + 2 * image[3];
        for (int i = 0; i < n; i++) at += image[6 + 2 * i] | image[7 + 2 * i] << 8;
        return image[at..(at + (image[6 + 2 * n] | image[7 + 2 * n] << 8))];
    }

    /// <summary>else if is the if nested in the else, with the one end: the same code, byte for byte.</summary>
    [Fact]
    public void ElseIfIsTheNestedIfWithOneEnd()
    {
        var m = Board();
        Start(m, "nest");
        string nested = Define(m,
            "def f(n : word) : byte",
            "  if n = 0",
            "    return 0",
            "  else",
            "    if n = 1 then",
            "      return 1",
            "    else",
            "      if n < 10",
            "        return 2",
            "      else",
            "        return 3",
            "      end",
            "    end",
            "  end",
            "end");
        Quit(m);
        Start(m, "chain");
        Assert.Equal(nested, Define(m,
            "def f(n : word) : byte",
            "  if n = 0",
            "    return 0",
            "  else if n = 1 then",
            "    return 1",
            "  else if n < 10",
            "    return 2",
            "  else",
            "    return 3",
            "  end",
            "end"));
        Assert.Matches(@"^g: \d+ bytes\n$", Define(m,
            "def g(n : word)",
            "  if n = 0",
            "    print \"zero\"",
            "  else if n = 1",
            "    print \"one\"",
            "  end",
            "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m,
            "def main",
            "  print f(0), f(1), f(5), f(50), \" \"",
            "  g(0)",
            "  g(1)",
            "  g(2)",
            "  print \"\\n\"",
            "end"));
        Assert.Equal("0123 zeroone\nfolio: chain, 3 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Assert.Equal("f, line 5: did not expect else\n", Define(m,
            "def f(n : word) : byte", "  if n = 0", "    return 0", "  else", "  else if n = 1", "  end", "end"));
        Quit(m);
        int size = int.Parse(nested.Split(':', ' ')[2]);
        Assert.Equal(CodeOf(m.Disk.Read("nest"), 1), CodeOf(m.Disk.Read("chain"), 1));
        Assert.Equal(size, CodeOf(m.Disk.Read("chain"), 1).Length);
        m.Disk.Check();
    }

    /// <summary>
    /// Brackets group conditions (not (...), and inside or, or inside and, nested); a bracket
    /// that starts an expression stays arithmetic; a condition assigned gives 0 or 1.
    /// </summary>
    [Fact]
    public void BracketsGroupConditions()
    {
        var m = Board();
        Start(m, "brackets");
        Assert.Matches(@"^t: \d+ bytes\n$", Define(m,
            "def t(a : word, b : word, c : word)",
            "  var x : byte",
            "  var w : word",
            "  x := not (a < b)",
            "  print x",
            "  x := (a < b or b < c) and c = 3",
            "  print x",
            "  x := a < b and (b < c or c = 0)",
            "  print x",
            "  x := not ((a = 1) or (b = 2 and c = 3))",
            "  print x",
            "  if (a + b) * 2 > c",
            "    print \"y\"",
            "  end",
            "  if (a < b) and not (c = 0) then",
            "    print \"Y\"",
            "  end",
            "  w := a < b",
            "  print w, \" \"",
            "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m,
            "def main",
            "  t(1, 2, 3)",
            "  t(2, 1, 0)",
            "  t(1, 2, 5)",
            "  print \"\\n\"",
            "end"));
        Assert.Equal("0110yY1 1001y0 0010yY1 \nfolio: brackets, 2 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>
    /// word [e] and int [e] read and write the word at e, the low byte first (READW, WRITEW),
    /// beside the byte [e] on the same memory; int [e] is signed.
    /// </summary>
    [Fact]
    public void WordsThroughAPointer()
    {
        var m = Board();
        Start(m, "words");
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m,
            "def main",
            "  var p, q : ptr",
            "  var i : int",
            "  p := alloc 8",
            "  word [p] := 0x1234",
            "  print [p], \" \", [p + 1], \" \", word [p], \"\\n\"",
            "  word [p + 2] := word [p] + 1",
            "  print word [p + 2], \"\\n\"",
            "  [p + 4] := 0xFE",
            "  [p + 5] := 0xFF",
            "  i := int [p + 4]",
            "  print i, \" \", int [p + 4], \" \", word [p + 4], \"\\n\"",
            "  int [p + 6] := -300",
            "  print int [p + 6], \" \", [p + 6], \" \", [p + 7], \"\\n\"",
            "  q := p + 2",
            "  print word [q] - word [p], \"\\n\"",
            "  free p",
            "end"));
        Assert.Equal("52 18 4660\n4661\n-2 -2 65534\n-300 212 254\n1\nfolio: words, 1 function\n", Line(m, "run", "> ", 2_000_000_000));
        Assert.Contains("did not expect", Define(m, "def bad", "  word p := 1", "end"));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>pin P in an expression is the pin's level, 0 or 1: inputs the test drives, an output read back, pin (i + 1).</summary>
    [Fact]
    public void PinIsAValue()
    {
        var m = Board();
        Start(m, "pins");
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m,
            "def main",
            "  var i : byte",
            "  pin 0 in",
            "  pin 1 in",
            "  pin 3 in",
            "  print pin 0, pin 1, \" \"",
            "  pin 2 out",
            "  pin 2 := 1",
            "  print pin 2",
            "  pin 2 := 0",
            "  print pin (1 + 1), \" \"",
            "  if pin 0 = 1 then",
            "    print \"h\"",
            "  end",
            "  if not pin 1",
            "    print \"l\"",
            "  end",
            "  for i in 0 .. 2",
            "    print pin (i + 1)",
            "  end",
            "  print \"\\n\"",
            "end"));
        m.Sbc.Via.A.ExternalLow = 0x02;                 // pin 1 held low, pins 0 and 3 high
        Assert.Equal("10 10 hl001\nfolio: pins, 1 function\n", Line(m, "run", "> ", 2_000_000_000));
        m.Sbc.Via.A.ExternalLow = 0x01;                 // pin 0 held low, pins 1 and 3 high
        Assert.Equal("01 10 101\nfolio: pins, 1 function\n", Line(m, "run", "> ", 2_000_000_000));
        m.Sbc.Via.A.ExternalLow = 0;
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>The bytes of the globals page in use, from the image.</summary>
    private static int GlobalsUsed(BiosMachine m, string name)
    {
        byte[] image = m.Disk.Read(name);
        int at = Enumerable.Range(0, image.Length - 3).First(i => image[i] == 'F' && image[i + 1] == 'O' && image[i + 2] == 'L' && image[i + 3] == 1);
        return image[at + 5];
    }

    /// <summary>
    /// A redefined task keeps its bytes of the globals page while its variables fit them, grows
    /// in place when they are the last in use, and else moves above the others: redefining
    /// takes no more bytes each time, and no task's variables meet another's.
    /// </summary>
    [Fact]
    public void ARedefinedTaskKeepsItsBytes()
    {
        var m = Board();
        Start(m, "bytes");
        Assert.Equal("", Line(m, "var g : word"));
        Assert.Equal("", Line(m, "var h : byte"));
        string[] a = { "task a", "  var c : word", "  c := 11", "  yield", "  print c, \" \", g, \" \", h, \" \"", "end" };
        Assert.Matches(@"^a: \d+ bytes\n$", Define(m, a));
        Assert.Equal("", Line(m, "var z : byte"));
        Quit(m);
        Assert.Equal(6, GlobalsUsed(m, "bytes"));       // g 0-1, h 2, a's c 3-4, z 5
        Start(m, "bytes");
        for (int i = 0; i < 3; i++) Assert.Matches(@"^a: \d+ bytes\n$", Define(m, a));
        Quit(m);
        Assert.Equal(6, GlobalsUsed(m, "bytes"));       // the same bytes each time
        Start(m, "bytes");
        Assert.Matches(@"^a: \d+ bytes\n$", Define(m,     // it grows: above z
            "task a", "  var c, k : word", "  c := 11", "  k := 22", "  yield", "  print c, \" \", k, \" \", g, \" \", h, \" \"", "end"));
        Assert.Matches(@"^b: \d+ bytes\n$", Define(m, "task b", "  var d : word", "  d := 33", "  yield", "  print d, \"\\n\"", "end"));
        Assert.Matches(@"^b: \d+ bytes\n$", Define(m,     // the last: grows in place
            "task b", "  var d, e : word", "  d := 33", "  e := 44", "  yield", "  print d, \" \", e, \"\\n\"", "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  g := 1000", "  h := 7", "  start a", "  start b", "end"));
        Assert.Equal("11 22 1000 7 33 44\nfolio: bytes, 3 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        Assert.Equal(14, GlobalsUsed(m, "bytes"));      // a 6-9, b 10-13
        Start(m, "bytes");
        Assert.Matches(@"^b: \d+ bytes\n$", Define(m, "task b", "  print \"b\\n\"", "end"));
        Quit(m);
        Assert.Equal(10, GlobalsUsed(m, "bytes"));      // the last: given back
        m.Disk.Check();
    }

    /// <summary>
    /// forget takes away a global, a function or a task no other source uses: a function leaves
    /// a hole the next def takes, a global its record, and bytes at the end of the globals page
    /// come back. With main forgotten, run starts the first function.
    /// </summary>
    [Fact]
    public void ForgetTakesAwayWhatNothingUses()
    {
        var m = UsrBoard(("gone.fol", "forget hello\n"));
        const string image = "usr/src/folio/forget";
        Start(m, "forget");
        Assert.Equal("", Line(m, "var a, b : word"));
        Assert.Matches(@"^hello: \d+ bytes\n$", Define(m, "def hello", "  print \"hi\\n\"", "end"));
        Assert.Matches(@"^f: \d+ bytes\n$", Define(m, "def f(x : word) : word", "  return x + 1", "end"));
        Assert.Matches(@"^g: \d+ bytes\n$", Define(m, "def g", "  b := f(1)", "  print b, \"\\n\"", "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  g", "end"));
        Assert.Matches(@"^t: \d+ bytes\n$", Define(m, "task t", "  var c : word", "  c := 1", "end"));
        Assert.Equal(6, m.Disk.Read(image)[3]);      // the start and five
        Assert.Equal(6, GlobalsUsed(m, image));      // a, b, t's c
        // used: refused
        Assert.Equal("f: still used by g\n", Line(m, "forget f"));
        Assert.Equal("b: still used by g\n", Line(m, "forget b"));
        Assert.Equal("no such name: x\n", Line(m, "forget x"));
        // a task and a global at the end: their bytes come back
        Assert.Equal("t: forgotten\n", Line(m, "forget t"));
        Assert.Equal(4, GlobalsUsed(m, image));
        Assert.Equal("a: forgotten\n", Line(m, "forget a"));
        Assert.Equal(4, GlobalsUsed(m, image));      // not the last: b is after it
        Assert.Equal("", Line(m, "var d : byte"));
        Assert.Equal(5, GlobalsUsed(m, image));
        Assert.Equal("d: forgotten\n", Line(m, "forget d"));
        Assert.Equal("", Line(m, "var d : byte"));
        Assert.Equal(5, GlobalsUsed(m, image));      // the same byte again
        // main forgotten: run starts the first function
        Assert.Equal("main: forgotten\n", Line(m, "forget main"));
        Assert.Equal("hi\nfolio: forget, 3 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Assert.Equal("g: forgotten\n", Line(m, "forget g"));
        Assert.Equal("var b : word\nvar d : byte\ndef hello\ndef f(x : word) : word\n", Line(m, "list"));
        Assert.Equal("no such name: g\n", Line(m, "list g"));
        // defined afresh, in the holes (one that does not compile leaves the hole)
        Assert.Equal("g, line 2: no such name: zz\n", Define(m, "def g", "  print zz", "end"));
        Assert.Equal("no such name: g\n", Line(m, "list g"));
        Assert.Matches(@"^g: \d+ bytes\n$", Define(m, "def g", "  print f(41), \"\\n\"", "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  g", "end"));
        Assert.Equal(6, m.Disk.Read(image)[3]);
        Assert.Equal("42\nfolio: forget, 4 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        Assert.Equal("42\n", m.Command("forget").Replace("\r", ""));
        // the image with its hole read again; forget in a load file
        Assert.Equal("folio: forget, 4 functions\n", Start(m, "forget"));
        Assert.Equal("hello: forgotten\n", Line(m, "load gone.fol"));
        Assert.Equal("var b : word\nvar d : byte\ndef f(x : word) : word\ndef g\ndef main\n", Line(m, "list"));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>
    /// vm -f N starts a program at its function N (ENTER 2, CALL N, HALT) instead of function 0;
    /// a bad N is refused. The image runs by its name with -f too.
    /// </summary>
    [Fact]
    public void VmStartsAtAFunction()
    {
        var m = UsrBoard();
        Start(m, "funs");
        Assert.Matches(@"^a: \d+ bytes\n$", Define(m, "def a", "  print \"a\\n\"", "end"));
        Assert.Matches(@"^b: \d+ bytes\n$", Define(m, "def b : word", "  print \"b\\n\"", "  return 7", "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  print \"main\\n\"", "end"));
        Quit(m);
        Assert.Equal("main\n", m.Command("vm funs").Replace("\r", ""));
        Assert.Equal("a\n", m.Command("vm funs -f 1").Replace("\r", ""));
        Assert.Equal("b\n", m.Command("vm funs -f 2").Replace("\r", ""));
        Assert.Equal("main\n", m.Command("vm funs -f 0").Replace("\r", ""));
        Assert.Equal("a\n", m.Command("funs -f 1").Replace("\r", ""));
        foreach (string bad in new[] { "-f 4", "-f 200", "-f x", "-f 1x", "-f", "-f -1" })
            Assert.Equal("Bad function\n", m.Command("vm funs " + bad).Replace("\r", ""));
        Assert.Equal("a\n", m.Command("vmd funs -f 1").Replace("\r", ""));
        m.Disk.Check();
    }

    /// <summary>
    /// A statement typed at the prompt runs at once: compiled as a hidden function saved after
    /// the others, which vm runs alone (-f); then folio comes back. A block statement reads its
    /// lines to its end. The hidden function is never listed or counted, and a load leaves it out.
    /// </summary>
    [Fact]
    public void AStatementAtThePromptRunsAtOnce()
    {
        var m = Board();
        Start(m, "now");
        Assert.Equal("", Line(m, "var total : word"));
        Assert.Equal("", Line(m, "var i : byte"));
        Assert.Matches(@"^square: \d+ bytes\n$", Define(m, "def square(n : word) : word", "  return n * n", "end"));
        Assert.Matches(@"^hello: \d+ bytes\n$", Define(m, "def hello", "  print \"hi\\n\"", "end"));
        const string back = "folio: now, 2 functions\n";
        Assert.Equal("49\n" + back, Line(m, "print square(7), \"\\n\"", "> ", 2_000_000_000));
        m.Mark();                                         // the cycles: to the output, and back
        m.Type("print square(7), \"\\n\"\r");
        m.WaitFor("\n", 50_000_000);
        long start = m.LastMatchCycle;
        m.WaitFor("49\n", 400_000_000);
        long output = m.LastMatchCycle - start;
        m.WaitFor("> ", 800_000_000);
        long prompt = m.LastMatchCycle - start;
        log.WriteLine($"a statement: {output:N0} cycles to its output, {prompt:N0} back to the prompt");
        Assert.True(output <= 301_055 * 11 / 10, $"{output} cycles to the output");
        Assert.True(prompt <= 755_385 * 11 / 10, $"{prompt} cycles back to the prompt");
        Assert.Equal("hi\n" + back, Line(m, "hello", "> ", 2_000_000_000));
        Assert.Equal("", Line(m, "if 1", ". "));
        Assert.Equal("", Line(m, "  total := square(3) + 1", ". "));
        Assert.Equal("10 " + back, Line(m, "  print total, \" \"", ". ") + Line(m, "end", "> ", 2_000_000_000));
        Assert.Equal("10\n" + back, Line(m, "print total, \"\\n\"", "> ", 2_000_000_000));   // kept from the statement before
        Assert.Equal("", Line(m, "for i in 1 .. 3", ". "));
        Assert.Equal("", Line(m, "  var k : word", ". "));
        Assert.Equal("", Line(m, "  k := i * 10", ". "));
        Assert.Equal("", Line(m, "  print k, \" \"", ". "));
        Assert.Equal("10 20 30 " + back, Line(m, "end", "> ", 2_000_000_000));
        Assert.Equal("no such name: nosuch\n", Line(m, "print nosuch"));
        Assert.Equal("", Line(m, "for i in 1 .. 2", ". "));
        Assert.Equal("", Line(m, "  print zz", ". "));
        Assert.Equal("line 2: no such name: zz\n", Line(m, "end"));
        Assert.Equal("wrong number of arguments for square\n", Line(m, "square"));
        // never a function of its own
        Assert.Equal("var total : word\nvar i : byte\ndef square(n : word) : word\ndef hello\n", Line(m, "list"));
        Assert.Equal(4, m.Disk.Read("now")[3]);           // the start, square, hello and the last statement
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  hello", "end"));
        Assert.Equal(4, m.Disk.Read("now")[3]);           // main took its place
        Assert.Equal("hi\nfolio: now, 3 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        Assert.Equal("hi\n", m.Command("now").Replace("\r", ""));
        m.Disk.Check();
    }

    /// <summary>
    /// Folio's globals live in its page (0x0400), which vm -k keeps from one statement to the
    /// next: 0 on a fresh start, on load, for a new var and before run; run's values are kept.
    /// vm without -k still starts the globals at 0.
    /// </summary>
    [Fact]
    public void GlobalsAreKeptFromOneStatementToTheNext()
    {
        var m = UsrBoard(("set.fol", "var h : word\n"));
        Start(m, "keep");
        Assert.Equal("", Line(m, "var total, g : word"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  print g, \"\\n\"", "  g := 77", "  total += 1", "end"));
        const string back = "folio: keep, 1 function\n";
        string Run(string line) => Line(m, line, "> ", 2_000_000_000);
        Assert.Equal(back, Run("total := 5"));
        Assert.Equal("5\n" + back, Run("print total, \"\\n\""));
        Assert.Equal(back, Run("total += 2"));
        Assert.Equal("7\n" + back, Run("print total, \"\\n\""));
        Assert.Equal("", Line(m, "var n : word"));                  // a new var starts at 0
        Assert.Equal("0 7\n" + back, Run("print n, \" \", total, \"\\n\""));
        Assert.Equal("0\n" + back, Run("run"));                     // run starts from 0 ...
        Assert.Equal("77 1\n" + back, Run("print g, \" \", total, \"\\n\""));   // ... and its values are kept
        Assert.Equal("0\n" + back, Run("run"));                     // from 0 again
        Assert.Equal(back, Run("g := 9"));
        Assert.Equal("h: var\n", Line(m, "load set.fol"));          // load: from 0
        Assert.Equal("0\nfolio: keep, 1 function\n", Run("print g, \"\\n\""));
        Assert.Equal(back, Run("total := 5"));
        Quit(m);
        Start(m, "keep");                                           // a fresh start: from 0
        Assert.Equal("0\n" + back, Run("print total, \"\\n\""));
        Assert.Equal(back, Run("total := 5"));
        Quit(m);
        Assert.Equal("0\n", m.Command("keep").Replace("\r", ""));   // vm without -k: from 0
        Assert.Equal("0\n", m.Command("vm keep -k").Replace("\r", ""));    // -k: g from the page (0), left at 77
        Assert.Equal("77\n", m.Command("vm keep -k").Replace("\r", ""));
        Assert.Equal("0\n", m.Command("vm keep").Replace("\r", ""));
        m.Disk.Check();
    }

    /// <summary>The two functions of isodd and iseven call each other: isodd is declared first.</summary>
    private static readonly string[][] OddEven =
    {
        new[] { "declare isodd(n : word) : byte" },
        new[] { "def iseven(n : word) : byte", "  if n = 0", "    return 1", "  end", "  return isodd(n - 1)", "end" },
        new[] { "def isodd(n : word) : byte", "  if n = 0", "    return 0", "  end", "  return iseven(n - 1)", "end" },
        new[] { "def main", "  print iseven(10), \" \", isodd(7), \" \", iseven(7), \"\\n\"", "end" },
    };

    /// <summary>declare makes a function that others can call before its def: typed at the prompt, then from a file.</summary>
    [Fact]
    public void DeclareLetsTwoFunctionsCallEachOther()
    {
        var m = UsrBoard(("oddeven.fol", string.Concat(OddEven.Select(lines => string.Join("\n", lines) + "\n"))));
        Start(m, "typed");
        Assert.Equal("isodd: declared\n", Line(m, OddEven[0][0]));
        Assert.Equal("declare isodd(n : word) : byte\n", Line(m, "list isodd"));
        foreach (var lines in OddEven.Skip(1)) Assert.Matches(@"^\w+: \d+ bytes\n$", Define(m, lines));
        Assert.Equal("1 1 0\nfolio: typed, 3 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        Start(m, "loaded");
        Assert.Matches(@"^isodd: declared\niseven: \d+ bytes\nisodd: \d+ bytes\nmain: \d+ bytes\n$", Line(m, "load oddeven.fol", "> ", 2_000_000_000));
        Assert.Equal("1 1 0\nfolio: loaded, 3 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>
    /// A def must match its declare; a declare for a function with a body, or for a task, is
    /// refused; run refuses while a function has no body, and the image run by its name stops
    /// cleanly at a call to one (its code is a HALT).
    /// </summary>
    [Fact]
    public void DeclareIsCheckedAndRunWaitsForTheBody()
    {
        var m = Board();
        Start(m, "decl");
        Assert.Equal("f: declared\n", Line(m, "declare f(a : word) : byte"));
        Assert.Equal("f: arguments differ from its declare\n", Define(m, "def f(a : byte) : byte", "  return a", "end"));
        Assert.Equal("f: arguments differ from its declare\n", Line(m, "declare f(a : word)"));
        Assert.Equal("declare f(a : word) : byte\n", Line(m, "list f"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  print \"a\\n\"", "  print f(1)", "  print \"b\\n\"", "end"));
        Assert.Equal("main: already defined\n", Line(m, "declare main"));
        Assert.Contains("did not expect task", Line(m, "declare task t"));
        Assert.Equal("not defined: f\n", Line(m, "run"));
        Quit(m);
        string text = m.Command("decl").Replace("\r", "");
        log.WriteLine(text);
        Assert.Equal("a\n", text);
        m.Disk.Check();
    }

    /// <summary>
    /// A function's arguments or type may change only while nothing else calls it: with callers
    /// (a function and a task) it is refused and the old one stays; with none it is taken; a
    /// change to its body alone is taken with callers too.
    /// </summary>
    [Fact]
    public void ChangedArgumentsAreRefusedWhileItIsCalled()
    {
        var m = Board();
        Start(m, "args");
        Assert.Matches(@"^f: \d+ bytes\n$", Define(m, "def f(a : word) : word", "  return a + 1", "end"));
        Assert.Matches(@"^g: \d+ bytes\n$", Define(m, "def g", "  print f(1), \"\\n\"", "end"));
        Assert.Matches(@"^t: \d+ bytes\n$", Define(m, "task t", "  print f(2)", "end"));
        // another argument, another argument size, another type: refused, the old f kept
        Assert.Equal("f: arguments changed; called by g, t\n", Define(m, "def f(a : word, b : word) : word", "  return a + b", "end"));
        Assert.Equal("f: arguments changed; called by g, t\n", Define(m, "def f(a : byte) : word", "  return a", "end"));
        Assert.Equal("f: arguments changed; called by g, t\n", Define(m, "def f(a : word) : int", "  return a", "end"));
        Assert.Equal("def f(a : word) : word\n  return a + 1\nend\n", Line(m, "list f"));
        // the body alone: taken, callers or not
        Assert.Matches(@"^f: \d+ bytes\n$", Define(m, "def f(a : word) : word", "  return a + 10", "end"));
        Assert.Equal("def f(a : word) : word\n  return a + 10\nend\n", Line(m, "list f"));
        // no callers: taken
        Assert.Matches(@"^h: \d+ bytes\n$", Define(m, "def h(a : word)", "  print a", "end"));
        Assert.Matches(@"^h: \d+ bytes\n$", Define(m, "def h(a : word, b : byte) : word", "  return a + b", "end"));
        Assert.Equal("def h(a : word, b : byte) : word\n  return a + b\nend\n", Line(m, "list h"));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>Keys for EDIT: after the first <paramref name="at"/> characters of the first line, <paramref name="text"/>; then save and leave.</summary>
    private static string InsertOnFirstLine(int at, string text) => string.Concat(Enumerable.Repeat("\x1B[C", at)) + text + "\x0B" + "D";

    /// <summary>
    /// A name changed in EDIT renames the function: the new name has the edited body, the old
    /// name is gone, and a call to the new name works.
    /// </summary>
    [Fact]
    public void ANameChangedInEditRenamesTheFunction()
    {
        var m = UsrBoard();
        Start(m, "demo");
        Assert.Matches(@"^sq: \d+ bytes\n$", Define(m, "def sq(n : word) : word", "  return n * n", "end"));
        // a rename that does not compile: the old one stays as it was
        EditKeys(m, "edit sq", InsertOnFirstLine(6, "2 x"));
        Assert.EndsWith("folio: demo, 1 function\nsq2, line 1: did not expect x\n> ", m.WaitFor("> ", 2_000_000_000).Replace("\r", ""));
        Assert.Equal("def sq(n : word) : word\n", Line(m, "list"));
        EditKeys(m, "edit sq", InsertOnFirstLine(6, "2"));
        Assert.Matches(@"folio: demo, 1 function\nsq2: \d+ bytes\n> $", m.WaitFor("> ", 2_000_000_000).Replace("\r", ""));
        Assert.Equal("def sq2(n : word) : word\n", Line(m, "list"));
        Assert.Equal("no such name: sq\n", Line(m, "list sq"));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.EndsWith("folio.tmp"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  print sq2(7), \"\\n\"", "end"));
        Assert.Equal("49\nfolio: demo, 2 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>A function still called (or started) elsewhere is not renamed: both stay as they were.</summary>
    [Fact]
    public void ARenameOfAFunctionStillCalledIsRefused()
    {
        var m = UsrBoard();
        Start(m, "demo");
        Assert.Matches(@"^sq: \d+ bytes\n$", Define(m, "def sq(n : word) : word", "  return n * n", "end"));
        Assert.Matches(@"^main: \d+ bytes\n$", Define(m, "def main", "  print \"sq \", sq(3), char 'q'", "end"));
        EditKeys(m, "edit sq", InsertOnFirstLine(6, "2"));
        Assert.EndsWith("folio: demo, 2 functions\nstill called: sq\n> ", m.WaitFor("> ", 2_000_000_000).Replace("\r", ""));
        Assert.Equal("def sq(n : word) : word\ndef main\n", Line(m, "list"));
        Assert.DoesNotContain(m.Disk.AllFiles(), f => f.Path.EndsWith("folio.tmp"));
        Assert.Equal("sq 9qfolio: demo, 2 functions\n", Line(m, "run", "> ", 2_000_000_000));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>A rename onto a name already taken changes nothing.</summary>
    [Fact]
    public void ARenameOntoATakenNameIsRefused()
    {
        var m = UsrBoard();
        Start(m, "demo");
        Assert.Matches(@"^sq: \d+ bytes\n$", Define(m, "def sq(n : word) : word", "  return n * n", "end"));
        Assert.Matches(@"^sq2: \d+ bytes\n$", Define(m, "def sq2(n : word) : word", "  return n + n", "end"));
        EditKeys(m, "edit sq", InsertOnFirstLine(6, "2"));
        Assert.EndsWith("folio: demo, 2 functions\nname taken: sq2\n> ", m.WaitFor("> ", 2_000_000_000).Replace("\r", ""));
        Assert.Equal("def sq(n : word) : word\n  return n * n\nend\n", Line(m, "list sq"));
        Assert.Equal("def sq2(n : word) : word\n  return n + n\nend\n", Line(m, "list sq2"));
        Quit(m);
        m.Disk.Check();
    }

    /// <summary>Types "edit name" at folio's prompt, waits for EDIT to show the file, then types the keys a few at a time.</summary>
    private void EditKeys(BiosMachine m, string line, string keys)
    {
        m.Mark();
        m.Type(line + "\r");
        m.Run(150_000_000);
        foreach (string part in System.Text.RegularExpressions.Regex.Split(keys, "(?=[\x0B\x11\x1B\r])"))
        {
            m.Type(part);
            m.Run(35_000_000);
        }
    }

    /// <summary>
    /// A program larger than free memory: 30 functions of over 200 bytes each (a string, and ten
    /// lines that read it), 3 that call 10 of them each, a task and main, made with load. f1 also
    /// keeps a string's address in a global, which main prints at the end, after many calls. It
    /// runs as usual, then again with the top of RAM at 0x4000 (as on a board with less memory),
    /// where vm hands it to vmd, which reads its functions from the image when they are called,
    /// and again as its few pages are reused. The output is the same: the kept string too.
    /// </summary>
    [Fact]
    public void AProgramLargerThanMemoryReadsItsPagesWhenCalled()
    {
        var text = new System.Text.StringBuilder("var keep : ptr\n");
        int x = 0;
        int[] Calls(int g) => Enumerable.Range((g - 1) * 10 + 1, 10).ToArray();
        int F(int k, int v)
        {
            string s = $"f{k:D2}strings";
            for (int i = 0; i < 10; i++) v = (v + s[i] * k) & 0xFFFF;
            return v;
        }
        for (int k = 1; k <= 30; k++)
        {
            text.Append($"def f{k}(x : word) : word\n  var s : ptr\n  s := \"f{k:D2}strings\"\n");
            if (k == 1) text.Append("  keep := \"kept across calls\"\n");
            for (int i = 0; i < 10; i++) text.Append($"  x := x + [s + {i}] * {k}\n");
            text.Append("  return x\nend\n");
        }
        for (int g = 1; g <= 3; g++)
        {
            text.Append($"def g{g}(x : word) : word\n");
            foreach (int k in Calls(g)) text.Append($"  x := f{k}(x)\n");
            text.Append("  return x\nend\n");
        }
        text.Append("def h\n  print g1(0), \"\\n\"\nend\n");      // ID 34: run alone by vm -f 34
        text.Append("task t\n  print \"task\\n\"\nend\n");
        text.Append("def main\n  var x : word\n  x := 0\n");
        for (int g = 1; g <= 3; g++) text.Append($"  x := g{g}(x)\n");
        text.Append("  print x, \"\\n\"\n");
        for (int g = 1; g <= 3; g++) text.Append($"  x := g{g}(x)\n");
        text.Append("  print x, \"\\n\"\n  var p : ptr\n  p := keep\n  while [p] <> 0\n    print char [p]\n    p += 1\n  end\n");
        text.Append("  print \"\\n\"\n  start t\nend\n");
        int alone = 0;
        foreach (int k in Calls(1)) alone = F(k, alone);
        for (int g = 1; g <= 3; g++) foreach (int k in Calls(g)) x = F(k, x);
        int first = x;
        for (int g = 1; g <= 3; g++) foreach (int k in Calls(g)) x = F(k, x);
        var m = UsrBoard(("big.fol", text.ToString()));
        Start(m, "big");
        string sizes = Line(m, "load big.fol", "> ", 8_000_000_000);
        log.WriteLine(sizes);
        Assert.Equal(37, sizes.Split('\n', StringSplitOptions.RemoveEmptyEntries).Length);
        Assert.DoesNotContain(",", sizes);                     // no errors
        Quit(m);
        string expected = $"{first}\n{x}\nkept across calls\ntask\n";
        long Run(string line = "big", string? output = null)
        {
            m.Mark();
            m.Type(line + "\r");
            m.WaitFor("\n", 50_000_000);
            long start = m.LastMatchCycle;
            string text;
            try { text = m.WaitFor("$ ", 2_000_000_000); }
            catch (TimeoutException) { log.WriteLine("STUCK:" + m.Output[^Math.Min(600, m.Output.Length)..]); throw; }
            Assert.Equal(output ?? expected, BoardConsole.BeforePrompt(text).Replace("\r", ""));
            return m.LastMatchCycle - start;
        }
        long inMemory = Run();
        //Run("big -f 34", $"{alone}\n");                         // h alone (vm -f)
        m.Sbc.Write(0x2B, 0x41);                                // RamTop: the heap ends at 0x4100
        long onDemand = Run();
        Run("big -f 34", $"{alone}\n");                         // h alone, by vmd (vm hands -f on)
        m.Sbc.Write(0x2B, 0xE0);
        log.WriteLine($"big: {inMemory:N0} cycles in memory, {onDemand:N0} with its pages read when called");
        Assert.True(onDemand > inMemory, "the pages were not read when called");
        m.Disk.Check();
    }

    /// <summary>A statement typed after a def runs at once against the image just made, and the image keeps its functions.</summary>
    [Fact]
    public void AStatementAfterADefRunsAndKeepsTheImage()
    {
        var m = Board();
        for (int a = 0x59; a < 0xDF; a++) m.Board.Poke((ushort)a, 0xFF);   // what another program left in zero page
        Assert.Equal("folio: demo, 0 functions\n", Start(m, "demo"));
        Assert.Equal("", Line(m, "var total : word"));
        Assert.Matches(@"^square: \d+ bytes\n$", Define(m, "def square(n : word) : word", "  return n * n", "end"));
        Assert.Equal("var total : word\ndef square(n : word) : word\n", Line(m, "list"));
        Assert.Equal("49\nfolio: demo, 1 function\n", Line(m, "print square(7), \"\\n\"", "> ", 2_000_000_000));
        Assert.Equal("var total : word\ndef square(n : word) : word\n", Line(m, "list"));
        Quit(m);
        m.Disk.Check();
    }
}
