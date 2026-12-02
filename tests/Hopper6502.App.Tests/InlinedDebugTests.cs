using Hopper6502.Asm;

namespace Hopper6502.IdeTests;

/// <summary>Stepping and the call stack in code the optimiser copied from one method into another.</summary>
public class InlinedDebugTests
{
    private const string Program = """
        program Test
        {
            #define CPU_65C02S
            #define HOPPER_BIOS_APPLET
            Hopper()
            {
                NOP
                once();
                INY
            }
            once()
            {
                INX
                INX
            }
        }
        """;

    // NOP at 0x0B00, the copy of once() at 0x0B01-0x0B02, INY at 0x0B03
    private const ushort Nop = 0x0B00, Copy = 0x0B01, Iny = 0x0B03;

    private static DebugMap Map()
    {
        string path = Path.Combine(Path.GetTempPath(), "InlinedDebugTests", "Test.asm");
        var result = Assembler.Assemble(path, new AssemblerOptions { ReadFile = p => p == Path.GetFullPath(path) ? Program : null });
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Equal("EA E8 E8 C8 60", string.Join(" ", result.Image.Select(b => b.ToString("X2"))));
        return new DebugMap(result);
    }

    [Fact]
    public void StepIntoStopsInTheCopiedMethod()
    {
        var map = Map();
        var into = new StepController(StepKind.Into, map, Nop, 0xF0);
        Assert.True(into.ShouldStop(Nop, 0xF0, 0xEA, Copy, 0xF0));
        Assert.Equal("Test.once", map.MethodAt(Copy)?.Name);
        Assert.Equal(13, map.LineAt(Copy)?.Line);
    }

    [Fact]
    public void StepOverRunsTheCopiedMethodWhole()
    {
        var map = Map();
        var over = new StepController(StepKind.Over, map, Nop, 0xF0);
        Assert.False(over.ShouldStop(Nop, 0xF0, 0xEA, Copy, 0xF0));
        Assert.False(over.ShouldStop(Copy, 0xF0, 0xE8, (ushort)(Copy + 1), 0xF0));
        Assert.True(over.ShouldStop((ushort)(Copy + 1), 0xF0, 0xE8, Iny, 0xF0));
    }

    [Fact]
    public void StepOutLeavesTheCopiedMethod()
    {
        var map = Map();
        var outStep = new StepController(StepKind.Out, map, Copy, 0xF0);
        Assert.False(outStep.ShouldStop(Copy, 0xF0, 0xE8, (ushort)(Copy + 1), 0xF0));
        Assert.True(outStep.ShouldStop((ushort)(Copy + 1), 0xF0, 0xE8, Iny, 0xF0));
    }

    [Fact]
    public void CallStackShowsTheCopiedMethodAndTheCall()
    {
        var map = Map();
        var stack = map.CallStack(_ => 0, (ushort)(Copy + 1), 0xFF);
        Assert.Equal(new[] { "Test.once", "Test.Hopper" }, stack.Select(f => f.Method));
        Assert.Equal(14, stack[0].Line?.Line);  // the second INX
        Assert.Equal(8, stack[1].Line?.Line);   // the call once();
    }
}
