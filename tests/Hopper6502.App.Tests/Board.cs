using System.Text;
using Hopper6502.Asm;

namespace Hopper6502.IdeTests;

/// <summary>
/// The emulated board driven on the test's thread: the BIOS in ROM, its serial output on a
/// terminal model, and an optional applet upload, as the IDE's timer does it.
/// </summary>
public sealed class Board : IDisposable
{
    /// <summary>A board running the old BIOS (or the new one, "new"), with 32K of RAM unless chosen.</summary>
    public Board(int ram = 32, string bios = "old")
    {
        var built = TestPaths.BuildBios(bios);
        if (bios == "new") ram = BoardConfig.RamFor(built.Origin);
        Session = new EmulatorSession(ram);
        Session.LoadRom(built.Image, built.Origin);
        Session.EraseEeprom();
        Session.Reset();
    }

    public EmulatorSession Session { get; }
    public TerminalModel Terminal { get; } = new();
    public AppletUploader? Uploader { get; set; }
    public StringBuilder Output { get; } = new();

    /// <summary>Runs until a condition holds, a stop (breakpoint, step) or a cycle limit. Returns the stop reason, if any.</summary>
    public StopReason RunUntil(Func<bool> done, long maxCycles = 400_000_000)
    {
        long ran = 0;
        while (ran < maxCycles)
        {
            var reason = Session.RunForCycles(80_000);
            ran += 80_000;
            Pump();
            if (reason != StopReason.None) return reason;
            if (done()) return StopReason.None;
        }
        throw new TimeoutException($"Not done after {maxCycles:N0} cycles. Screen:\n{Terminal.ScreenText()}");
    }

    /// <summary>Moves the board's output to the terminal and the uploader, and the uploader's typing to the board.</summary>
    public void Pump()
    {
        var bytes = Session.TakeOutput();
        if (bytes.Count == 0) return;
        Terminal.Feed(bytes);
        string text = Encoding.ASCII.GetString(bytes.ToArray());
        Output.Append(text);
        if (Uploader != null && Uploader.OnOutput(text) is { } reply) Session.Send(reply);
    }

    /// <summary>Boots to the prompt.</summary>
    public void BootToPrompt() => RunUntil(() => Terminal.ScreenText().EndsWith(">", StringComparison.Ordinal));

    /// <summary>Uploads the hello applet (formatting the blank EEPROM) and stops at its first instruction if asked.</summary>
    public AssemblyResult StartHello()
    {
        var hello = TestPaths.BuildHello();
        Assert.True(hello.Success, string.Join("\n", hello.Messages));
        Uploader = new AppletUploader(AppletUploader.FileNameFor("IdeHello"), hello.ToIntelHex(), formatFirst: Session.EepromIsBlank);
        return hello;
    }

    public void Dispose() => Session.Dispose();
}
