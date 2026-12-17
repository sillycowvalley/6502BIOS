using Hopper6502.Hopper.Compiler;
using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// hvmd, the debugger's VM (Applets/Hopper/VM/hvmd.asm, Stub.asm): a debug build run on the board,
/// driven through the console as the IDE drives it, by the machine-mode lines; its answers come
/// back in APC frames (ESC _ text ESC \).
/// </summary>
public class HvmdTests
{
    private readonly ITestOutputHelper log;

    public HvmdTests(ITestOutputHelper log) { this.log = log; }

    private const string Source = """
        program Probe
        {
            uses "/Source/System/System"
            uses "/Source/System/IO"

            uint Square(uint n)
            {
                uint result = n * n;
                return result;
            }

            Hopper()
            {
                uint a = 3;
                uint b = Square(a);
                IO.WriteLn(b.ToString());
                char c = IO.Read();
                IO.Write(c);
                IO.WriteLn("done");
            }
        }
        """;

    // the lines of Source (1-based)
    private const int SquareBody = 8, Entry = 14, CallLine = 15, WriteLine = 16, ReadLine = 17;

    private static HopperResult Build(string source)
    {
        string path = Path.Combine(TestPaths.Repo("Applets/Hopper"), "Probe.hs");
        var result = HopperCompiler.Compile(path, new HopperOptions
        {
            Root = TestPaths.Repo("Applets/Hopper"),
            ReadFile = p => p == path ? source : File.Exists(p) ? File.ReadAllText(p) : null,
            Debug = true,
        });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        return result;
    }

    private sealed class Session
    {
        public required BiosMachine Machine { get; init; }
        public required HopperSymbols Symbols { get; init; }

        /// <summary>The next frame's text.</summary>
        public string Frame(long maxCycles = 200_000_000)
        {
            Machine.WaitFor("\x1B_", maxCycles);
            string text = Machine.WaitFor("\x1B\\", maxCycles);
            return text[..^2];
        }

        /// <summary>Sends a line and returns the frame that answers it.</summary>
        public string Ask(string line)
        {
            Machine.Type(line + "\r");
            return Frame();
        }

        public void Send(string line) => Machine.Type(line + "\r");

        /// <summary>The program's own output: the console without hvmd's frames.</summary>
        public string Text => System.Text.RegularExpressions.Regex.Replace(Machine.Output.Replace("\r", ""), "\x1B_[^\x1B]*\x1B\\\\", "");

        public override string ToString() => Machine.Output.Replace("\x1B", "<ESC>");

        /// <summary>The line the program stopped at, from "stop W".</summary>
        public int Stopped()
        {
            string frame = Frame();
            Assert.StartsWith("stop ", frame);
            var place = Symbols.Place(Convert.ToInt32(frame[5..], 16));
            Assert.NotNull(place);
            Assert.EndsWith("Probe.hs", place!.Value.File);
            return place.Value.Line;
        }

        public string Word(int line) => Symbols.Word(Symbols.Files.First(f => f.EndsWith("Probe.hs")), line)!.Value.ToString("X4");
    }

    private Session Start(string source = Source)
    {
        var build = Build(source);
        Assert.Equal(2, build.Program!.Flags & 2);
        var m = new BiosMachine(boot: false);
        m.Disk.Write("bin/hvmd", Builds.Applet("Hopper/VM/hvmd.asm").Image, true);
        m.Disk.Write("probe", build.Program.ToBytes(), (byte)0x20);
        m.Boot();
        m.Mark();
        m.Type("hvmd probe\r");
        var symbols = HopperSymbols.Parse(build.Symbols);
        log.WriteLine(build.Hasm[build.Hasm.IndexOf(".MAIN")..]);
        log.WriteLine(build.Symbols.Split('\n').Count(l => l.StartsWith('X')) + " LINEs");
        return new Session { Machine = m, Symbols = symbols };
    }

    [Fact]
    public void ItStopsAtTheFirstLineThenRunsToTheEnd()
    {
        var s = Start();
        Assert.Equal(Entry, s.Stopped());
        s.Send("c");
        s.Machine.WaitFor("9", 50_000_000);
        s.Send("k 41");
        Assert.Equal("end", s.Frame());
        Assert.Contains("9\nAdone\n", s.Text);
    }

    /// <summary>
    /// hvmd's calls stop at 224 deep (fault 0x06): its breakpoints, keys and command line sit above
    /// them in the call stack's pages, which a deep recursion must not reach; 223 calls run.
    /// </summary>
    [Theory]
    [InlineData(223, "222")]
    [InlineData(224, "fault 0x06")]
    public void ItsCallsStopBelowTheStubsBuffers(int depth, string expected)
    {
        var s = Start($$"""
            program Probe
            {
                uses "/Source/System/System"
                uses "/Source/System/IO"
                uint Deep(uint n) { if (n == 0) { return 0; } return Deep(n - 1) + 1; }
                Hopper()
                {
                    IO.WriteLn(Deep({{depth - 1}}).ToString());
                }
            }
            """);
        s.Frame();                                     // stopped at the first line
        Assert.Equal("ok", s.Ask("b 0001"));           // a breakpoint the program never reaches, in the table
        s.Send("c");
        s.Machine.WaitFor(expected, 200_000_000);
        Assert.Contains(expected, s.Text);
    }

    [Fact]
    public void ABreakpointStopsTheProgramAndStepsGoInOverAndOut()
    {
        var s = Start();
        Assert.Equal(Entry, s.Stopped());
        Assert.Equal("ok", s.Ask("b " + s.Word(CallLine)));
        s.Send("c");
        Assert.Equal(CallLine, s.Stopped());
        s.Send("s");                                   // into Square
        int line = s.Stopped();
        Assert.True(line < Entry, $"stopped at {line}");
        while (line != SquareBody)
        {
            s.Send("s");
            line = s.Stopped();
        }
        s.Send("o");                                   // out of Square: the next line in Hopper()
        Assert.Equal(WriteLine, s.Stopped());
        s.Send("n");                                   // over IO.WriteLn
        Assert.Equal(ReadLine, s.Stopped());
        Assert.Equal("ok", s.Ask("D"));
        s.Send("k 7A");
        s.Send("c");
        Assert.Equal("end", s.Frame());
        Assert.Contains("9\nzdone\n", s.Text);
    }

    /// <summary>"!" stops a program that never stops by itself, at its next line.</summary>
    [Fact]
    public void BreakStopsARunningProgram()
    {
        var s = Start("""
            program Probe
            {
                uses "/Source/System/System"
                Hopper()
                {
                    uint n = 0;
                    loop
                    {
                        n++;
                    }
                }
            }
            """);
        Assert.Equal(6, s.Stopped());
        s.Send("c");
        s.Machine.Run(5_000_000);
        s.Send("!");
        Assert.Equal(9, s.Stopped());
        s.Send("q");
        Assert.Equal("end", s.Frame());
    }

    [Fact]
    public void RegistersAndMemoryAreRead()
    {
        var s = Start();
        Assert.Equal(Entry, s.Stopped());
        Assert.Equal("ok", s.Ask("b " + s.Word(SquareBody)));
        s.Send("c");
        Assert.Equal(SquareBody, s.Stopped());
        string[] r = s.Ask("r").Split(' ');           // r P B C S F
        Assert.Equal("r", r[0]);
        int pc = Convert.ToInt32(r[1], 16), image = Convert.ToInt32(r[2], 16), depth = Convert.ToInt32(r[3], 16);
        Assert.Equal("Probe.Square", s.Symbols.MethodAt(pc));
        Assert.Equal(1, depth);
        string[] m = s.Ask($"m DC{depth - 1:X2} 1").Split(' ');   // the call stack's return address: low byte
        string[] h = s.Ask($"m DD{depth - 1:X2} 1").Split(' ');
        int returnTo = Convert.ToInt32(h[2] + m[2], 16) - image;
        Assert.Equal("Hopper", s.Symbols.MethodAt(returnTo));
        Assert.Equal(CallLine, s.Symbols.Place(s.Symbols.WordBefore(returnTo)!.Value)!.Value.Line);
        Assert.Equal("?", s.Ask("x"));
        s.Send("q");
        Assert.Equal("end", s.Frame());
    }
}
