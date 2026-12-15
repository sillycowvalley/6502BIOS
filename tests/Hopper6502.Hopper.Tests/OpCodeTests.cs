using System.Text.RegularExpressions;

namespace Hopper6502.Hopper.Tests;

/// <summary>The VM's instruction numbers: OpCode.cs and Applets/VM/OpCodes.asm say the same.</summary>
public class OpCodeTests
{
    private static string Asm => File.ReadAllText(TestPaths.Repo("Applets/VM/OpCodes.asm"));

    [Fact]
    public void TheVmHasEveryOpCodeWithItsNumber()
    {
        var enumBody = Asm[Asm.IndexOf("enum OpCode", StringComparison.Ordinal)..];
        enumBody = enumBody[..enumBody.IndexOf('}')];
        var asm = Regex.Matches(enumBody, @"(\w+)\s*=\s*0x([0-9A-F]+)")
            .ToDictionary(m => m.Groups[1].Value, m => Convert.ToByte(m.Groups[2].Value, 16));
        var cs = Enum.GetValues<OpCode>().ToDictionary(o => o.ToString(), o => (byte)o);
        Assert.Equal(cs.OrderBy(kv => kv.Key), asm.OrderBy(kv => kv.Key));
    }

    [Fact]
    public void VasmsTableHasEveryOpCodeWithItsOperand()
    {
        var rows = Regex.Matches(Asm, @"OpCode\.(\w+),\s*Arguments\.(\w+),\s*(\d+),")
            .ToDictionary(m => m.Groups[1].Value, m => (Kind: m.Groups[2].Value, Length: int.Parse(m.Groups[3].Value)));
        foreach (var op in Enum.GetValues<OpCode>())
        {
            Assert.True(rows.ContainsKey(op.ToString()), $"{op} is not in vasm's table");
            Assert.Equal(OpCodes.OperandOf(op).ToString(), rows[op.ToString()].Kind);
            Assert.Equal(op.ToString().Length, rows[op.ToString()].Length);
        }
        Assert.Equal(Enum.GetValues<OpCode>().Length, rows.Count);
    }

    [Fact]
    public void EveryOpCodeIsEven() =>
        Assert.All(Enum.GetValues<OpCode>(), o => Assert.Equal(0, (byte)o % 2));

    [Fact]
    public void TheServicesAreTheVmsTable()
    {
        string services = File.ReadAllText(TestPaths.Repo("Applets/VM/Services.asm"));
        var table = services[services.IndexOf("serviceTable = {", StringComparison.Ordinal)..];
        table = table[(table.IndexOf('{') + 1)..table.IndexOf('}')];
        var names = table.Split(',').Select(n => n.Trim()).Where(n => n.Length > 0).ToArray();
        var cs = Enum.GetValues<Service>().OrderBy(s => (byte)s).Select(s => s.ToString().ToLowerInvariant()).ToArray();
        Assert.Equal(cs, names.Select(n => n.ToLowerInvariant()));
        Assert.Contains($"serviceCount  = {names.Length};", services);
    }
}
