namespace Hopper6502;

/// <summary>How a step ends, as in Visual Studio: F11 into calls, F10 over them, Shift+F11 out of the method.</summary>
public enum StepKind { Into, Over, Out }

/// <summary>
/// Decides, one instruction at a time, where a source-level step stops. Lines come from the
/// assembler's line map; calls and returns are seen in the stack pointer (JSR pushes two bytes,
/// RTS pulls them). Code run by an interrupt taken during the step (the BIOS's 1 ms timer) is
/// stepped over whatever the kind, so F11 does not land in the IRQ handler. UI-free.
/// </summary>
public sealed class StepController
{
    private const byte Rts = 0x60, Rti = 0x40, Brk = 0x00;

    private readonly StepKind kind;
    private readonly DebugMap map;
    private readonly byte startSp;
    private readonly LineKey? startLine;
    private int interruptSp = -1;

    /// <summary>Starts a step from the CPU's current PC and SP.</summary>
    public StepController(StepKind kind, DebugMap map, ushort pc, byte sp)
    {
        this.kind = kind;
        this.map = map;
        startSp = sp;
        startLine = map.LineAt(pc);
    }

    public StepKind Kind => kind;

    /// <summary>
    /// Called after each instruction (or interrupt entry) with the state before and after it and
    /// the opcode that was at the old PC. True when the step should stop here.
    /// </summary>
    public bool ShouldStop(ushort pcBefore, byte spBefore, byte opcode, ushort pc, byte sp)
    {
        // an interrupt was taken (three bytes pushed by something that was not BRK): run until its RTI
        if (interruptSp < 0 && opcode != Brk && sp == (byte)(spBefore - 3) && opcode != 0x20)
        {
            interruptSp = spBefore;
            return false;
        }
        if (interruptSp >= 0)
        {
            if (sp < interruptSp) return false;
            interruptSp = -1;
        }

        switch (kind)
        {
            case StepKind.Out:
                return sp > startSp && opcode is Rts or Rti;

            case StepKind.Over:
                if (sp < startSp) return false;                 // inside a call made by this line
                if (sp > startSp) return map.LineStartingAt(pc) != null; // returned: the caller's next line
                return NewLine(pcBefore, pc);

            default:
                return NewLine(pcBefore, pc);
        }
    }

    /// <summary>At the code of a different line, or jumped back to the start of this one (a loop).</summary>
    private bool NewLine(ushort pcBefore, ushort pc)
    {
        var line = map.LineStartingAt(pc);
        if (line == null) return false;
        if (startLine == null) return true;
        return !line.Value.SameAs(startLine.Value) || pc < pcBefore;
    }
}
