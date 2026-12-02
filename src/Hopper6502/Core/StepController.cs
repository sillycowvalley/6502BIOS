namespace Hopper6502;

/// <summary>How a step ends, as in Visual Studio: F11 into calls, F10 over them, Shift+F11 out of the method.</summary>
public enum StepKind { Into, Over, Out }

/// <summary>
/// Decides, one instruction at a time, where a source-level step stops. Lines come from the
/// assembler's line map; calls and returns are seen in the stack pointer (JSR pushes two bytes,
/// RTS pulls them); code the optimiser copied from another method in place of a call counts as
/// a call too. Code run by an interrupt taken during the step (the BIOS's 1 ms timer) is
/// stepped over whatever the kind, so F11 does not land in the IRQ handler. UI-free.
/// </summary>
public sealed class StepController
{
    private const byte Rts = 0x60, Rti = 0x40, Brk = 0x00;

    private readonly StepKind kind;
    private readonly DebugMap map;
    private readonly byte startSp;
    private readonly LineKey? startLine;
    private readonly int startDepth;
    private int interruptSp = -1;
    private ushort interruptedAt;

    /// <summary>Starts a step from the CPU's current PC and SP.</summary>
    public StepController(StepKind kind, DebugMap map, ushort pc, byte sp)
    {
        this.kind = kind;
        this.map = map;
        startSp = sp;
        startLine = map.LineAt(pc);
        startDepth = map.InlineDepth(pc);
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
            interruptedAt = pcBefore;
            return false;
        }
        if (interruptSp >= 0)
        {
            if (sp < interruptSp) return false;
            interruptSp = -1;
            // back from the handler: compare with where the interrupt was taken, not with the
            // handler's RTI (which may be at a higher address and look like a jump back)
            pcBefore = interruptedAt;
        }

        switch (kind)
        {
            case StepKind.Out:
                if (sp > startSp) return opcode is Rts or Rti;
                // out of a method the optimiser copied into its caller: no RTS, the code just ends
                // (lands back in the code of the method it was copied into)
                return sp == startSp && map.InlineDepth(pc) < startDepth && map.MethodAt(pc) != null;

            case StepKind.Over:
                if (sp < startSp) return false;                 // inside a call made by this line
                if (sp > startSp) return map.LineStartingAt(pc) != null; // returned: the caller's next line
                // code copied in place of a call counts as a call
                int depth = map.InlineDepth(pc);
                if (depth > startDepth) return false;
                if (depth < startDepth) return map.LineStartingAt(pc) != null;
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
