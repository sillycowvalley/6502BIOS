namespace Hopper6502.Asm.Tests;

/// <summary>The disassembler reads back what the assembler writes.</summary>
public class DisassemblerTests
{
    [Fact]
    public void EveryOpcodeDecodesToTheInstructionItIs()
    {
        int found = 0;
        foreach (string mnemonic in Opcodes.AllMnemonics)
            foreach (Mode mode in Enum.GetValues<Mode>())
            {
                if (!Opcodes.TryGet(mnemonic, mode, CpuKind.Wdc65C02S, out byte opcode)) continue;
                Assert.True(Opcodes.TryDecode(opcode, CpuKind.Wdc65C02S, out string back, out Mode backMode));
                Assert.Equal((mnemonic, mode), (back, backMode));
                found++;
            }
        Assert.Equal(found, Enumerable.Range(0, 256).Count(op => Opcodes.TryDecode((byte)op, CpuKind.Wdc65C02S, out _, out _)));
    }

    [Theory]
    [InlineData(new byte[] { 0xA9, 0x0A }, "LDA #0x0A")]
    [InlineData(new byte[] { 0x91, 0x7C }, "STA [0x7C], Y")]
    [InlineData(new byte[] { 0x92, 0x80 }, "STA [0x80]")]
    [InlineData(new byte[] { 0x20, 0x34, 0x12 }, "JSR 0x1234")]
    [InlineData(new byte[] { 0x7C, 0x00, 0x09 }, "JMP [0x0900, X]")]
    [InlineData(new byte[] { 0xBD, 0x00, 0x09 }, "LDA 0x0900, X")]
    [InlineData(new byte[] { 0x0A }, "ASL A")]
    [InlineData(new byte[] { 0x64, 0x74 }, "STZ 0x74")]
    [InlineData(new byte[] { 0x03 }, ".byte 0x03")]
    public void InstructionsReadAsHopperAssemblyWritesThem(byte[] bytes, string text)
    {
        var memory = new byte[0x10000];
        bytes.CopyTo(memory, 0x0800);
        var instruction = Disassembler.Decode(memory, 0x0800);
        Assert.Equal(text, instruction.Text);
        Assert.Equal(bytes.Length, instruction.Length);
    }

    [Fact]
    public void ABranchShowsWhereItGoes()
    {
        var memory = new byte[0x10000];
        memory[0x0810] = 0xD0; memory[0x0811] = 0xFC;     // BNE back to 0x080E
        memory[0x0820] = 0x0F; memory[0x0821] = 0x70; memory[0x0822] = 0x02;   // BBR0 0x70, 0x0825
        Assert.Equal("BNE 0x080E", Disassembler.Decode(memory, 0x0810).Text);
        Assert.Equal("BBR0 0x70, 0x0825", Disassembler.Decode(memory, 0x0820).Text);
    }
}
