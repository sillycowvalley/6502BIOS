using Hopper6502.Asm;

namespace Hopper6502.Asm.Tests;

/// <summary>
/// Assembling with only the optimisations the board's own assembler makes
/// (AssemblerOptions.AsTheBoard, BoardOptimiser): each method on its own, nothing copied between
/// methods. Applets/Asm makes these bytes too (AsmTests on the emulated board).
/// </summary>
public class BoardBuildTests
{
    private static string Board(string program)
    {
        var result = Assembler.Assemble(Source.PathOf("Main.asm"), new AssemblerOptions
        {
            ReadFile = path => path == Source.PathOf("Main.asm") ? program : null,
            AsTheBoard = true,
        });
        return Source.Hex(Source.Bytes(result));
    }

    private static string Applet(string body, string declarations = "") =>
        Board("program Test\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n" + declarations + "\nHopper()\n{\n" + body + "\n}\n}\n");

    [Fact]
    public void BranchOverJumpBecomesOneBranch()
    {
        // BNE +2; BRA brk; BRA top; brk: becomes BEQ brk; BRA top, then BNE top
        Assert.Equal("E8 D0 FD 60", Applet("loop { INX if (Z) { break; } }"));
    }

    [Fact]
    public void AJumpToRtsIsRts()
    {
        // the then-branch's BRA to the closing RTS is an RTS
        Assert.Equal("F0 02 E8 60 CA 60", Applet("if (NZ) { INX } else { DEX }"));
    }

    [Fact]
    public void ACallBeforeRtsIsAJump()
    {
        Assert.Equal("4C 03 0B E8 60", Applet("f();", "f() { INX }"));
    }

    [Fact]
    public void WhatCanNeverRunGoes()
    {
        // the closing RTS after return
        Assert.Equal("E8 60", Applet("INX return;"));
    }

    [Fact]
    public void MethodsAreNotCopiedIntoTheirCallers()
    {
        // the IDE's own build copies f (small) in place of each call
        Assert.Equal("20 08 0B 20 08 0B C8 60 E8 60", Applet("f(); f(); INY", "f() { INX }"));
    }

    [Fact]
    public void RawBranchOffsetsLeaveTheMethodAsWritten()
    {
        // (both RTSs stay)
        Assert.Equal("D0 00 80 00 60 60", Applet("BNE +0 BRA end end: return;"));
    }
}
