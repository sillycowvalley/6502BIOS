using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// The idle fast-forward (<see cref="HopperBoard.FastForward"/>) changes nothing but speed: each board
/// runs the same session with it on and off, and every character must leave at the same cycle, with
/// the same registers, memory and timers at the end.
/// </summary>
public class FastForwardTests
{
    private static void Session(BoardConsole console)
    {
        console.Boot();
        console.Run(3_000_000);                         // idle at the prompt: the VIA tick interrupts the wait
        console.Command("MEM");
        console.Command("DIR");
        console.Mark();
        console.Type("DIR XYZ\b\b\b\b\r");             // typed at the line speed, a key at a time
        console.WaitFor("> ");
        console.Run(1_234_567);
        console.Command("NOSUCH");
        console.Run(2_000_000);
    }

    private static void Same(BoardConsole on, BoardConsole off)
    {
        Session(on);
        Session(off);
        Assert.Equal(off.Output, on.Output);
        Assert.Equal(off.Stamps, on.Stamps);
        Cpu65C02 a = on.Board.Cpu, b = off.Board.Cpu;
        Assert.Equal((b.Cycles, b.PC, b.A, b.X, b.Y, b.SP, b.P, b.Waiting), (a.Cycles, a.PC, a.A, a.X, a.Y, a.SP, a.P, a.Waiting));
        Assert.Equal(off.Board.PeekMemory(0x0000, 0x10000), on.Board.PeekMemory(0x0000, 0x10000));
        Via65C22 x = on.Board.Via, y = off.Board.Via;
        Assert.Equal((y.Timer1Counter, y.Timer2Counter, y.Irq), (x.Timer1Counter, x.Timer2Counter, x.Irq));
        Assert.Equal(0, off.Board.FastForwardedCycles);
        Assert.True(on.Board.FastForwardedCycles > on.Cycles / 2, $"only {on.Board.FastForwardedCycles} of {on.Cycles} cycles fast-forwarded");
    }

    private static T Off<T>(T console) where T : BoardConsole
    {
        console.Board.FastForward = false;
        return console;
    }

    [Fact]
    public void V1IsTheSameWithAndWithoutFastForward() =>
        Same(new BiosMachine(boot: false), Off(new BiosMachine(boot: false)));

    [Fact]
    public void V2IsTheSameWithAndWithoutFastForward() =>
        Same(new BiosMachineV2(boot: false), Off(new BiosMachineV2(boot: false)));

    [Fact]
    public void V3IsTheSameWithAndWithoutFastForward() =>
        Same(new BiosMachineV3(boot: false), Off(new BiosMachineV3(boot: false)));
}
