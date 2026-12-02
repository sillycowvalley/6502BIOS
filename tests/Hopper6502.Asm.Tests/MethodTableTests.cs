namespace Hopper6502.Asm.Tests;

public class MethodTableTests
{
    private const string Source = """
        program T
        {
            #define CPU_65C02
            #define ROM_8K
            const uint[] table = { First, Second };
            First()  { LDA #1 }
            Second() { LDA #2 }
            Hopper()
            {
                LDX #2
                JMP [table, X]
            }
        }
        """;

    [Fact]
    public void MethodsNamedOnlyInADataTableAreAssembled()
    {
        var options = new AssemblerOptions { ReadFile = path => path.EndsWith("T.asm") ? Source : null };
        var result = Assembler.Assemble("T.asm", options);
        Assert.True(result.Success, string.Join("\n", result.Messages));

        int table = result.Symbols["T.table"];
        int first = result.Symbols["T.First"];
        int second = result.Symbols["T.Second"];
        Assert.Equal(first, result.Memory[table] | (result.Memory[table + 1] << 8));
        Assert.Equal(second, result.Memory[table + 2] | (result.Memory[table + 3] << 8));
        Assert.Equal(0xA9, result.Memory[second]); // LDA #2
        Assert.Equal(0x02, result.Memory[second + 1]);
    }
}
