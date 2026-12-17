using System.Text;
using Hopper6502.Hopper.Compiler;

namespace Hopper6502.IdeTests;

/// <summary>The IDE's side of hvmd's protocol, without a board: frames in, lines out.</summary>
public class HopperRemoteTests
{
    private const string Hsym = "F 0 /p/Probe.hs\nM 0 MAIN\nM 40 Probe.Twice\nX 2 14\nX 20 15\nX 44 10\n";

    private static (HopperRemote Remote, List<string> Sent) Remote(bool stopAtEntry = false)
    {
        var sent = new List<string>();
        var remote = new HopperRemote(HopperSymbols.Parse(Hsym), sent.Add) { StopAtEntry = stopAtEntry };
        return (remote, sent);
    }

    private static List<byte> Feed(HopperRemote remote, string text) => remote.Filter(Encoding.ASCII.GetBytes(text));

    [Fact]
    public void FramesAreTakenOutEvenAcrossChunks()
    {
        var (remote, _) = Remote(stopAtEntry: true);
        var plain = new List<byte>();
        plain.AddRange(Feed(remote, "hi\x1B[1m\x1B"));
        plain.AddRange(Feed(remote, "_stop 00"));
        plain.AddRange(Feed(remote, "0E\x1B\\there"));
        Assert.Equal("hi\x1B[1mthere", Encoding.ASCII.GetString(plain.ToArray()));
        Assert.True(remote.Active);
        Assert.False(remote.Stopped);                       // its call stack is asked for first
    }

    [Fact]
    public void AStopAsksForTheCallStackThenShowsIt()
    {
        var (remote, sent) = Remote();
        remote.SetBreakpoints(new[] { new LineKey("/p/Probe.hs", 10) });
        Feed(remote, "\x1B_stop 000E\x1B\\");               // the first line: on to the breakpoint
        Assert.Equal(new[] { "b 000A", "c" }, sent);
        Feed(remote, "\x1B_ok\x1B\\\x1B_stop 000A\x1B\\");
        Assert.Equal("r", sent[^1]);
        Feed(remote, "\x1B_r 002E 2000 01 F8 F9 3000\x1B\\");   // in Twice, one call deep, the image at 0x2000
        Assert.Equal(new[] { "m DC00 40", "m DD00 40", "m DE00 40" }, sent.TakeLast(3));   // the call stack, in blocks
        static string Block(byte first) => first.ToString("X2") + new string('0', 126);   // 64 bytes, the first given
        Feed(remote, "\x1B_m DC00 " + Block(0x10) + "\x1B\\\x1B_m DD00 " + Block(0x20) + "\x1B\\\x1B_m DE00 " + Block(0xFA) + "\x1B\\");
        // it returns to 0x2010: image offset 16, after line 14's LINE (at 2); the caller's BP 0xFA
        Assert.True(remote.Stopped);
        Assert.Equal(HopperStop.Breakpoint, remote.Reason);
        Assert.Equal(10, remote.CurrentLine?.Line);
        Assert.Equal(new[] { "Probe.Twice 10", "Hopper 14" }, remote.CallStack.Select(f => $"{f.Method} {f.Line?.Line}"));
        Assert.Equal(new[] { 0xF9, 0xFA }, remote.Frames.Select(f => f.Bp));
        Assert.Equal(0x3000, remote.Machine!.Globals);

        remote.Step(StepKind.Out);
        Assert.Equal("o", sent[^1]);
        Assert.False(remote.Stopped);
        Feed(remote, "\x1B_end\x1B\\");
        Assert.True(remote.Ended);
        Assert.False(remote.Active);
    }

    [Fact]
    public void KeysGoAsKLinesWhileTheProgramRuns()
    {
        var (remote, _) = Remote(stopAtEntry: true);
        Assert.Null(remote.KeysLines(new byte[] { 0x41 }));          // before hvmd: as they are (the shell's)
        Feed(remote, "\x1B_stop 000E\x1B\\");
        Assert.Equal(new[] { "k 41 0D" }, remote.KeysLines(new byte[] { 0x41, 0x0D }));
        Assert.Null(remote.KeysLines(new byte[] { 0x03 }));          // Ctrl+C: as it is, the BIOS breaks the program
        Assert.Equal(2, remote.KeysLines(new byte[20])!.Count);      // 12 a line
    }
}
