using System.Text.RegularExpressions;

namespace Hopper6502.Hopper.Tests;

/// <summary>The VM's instruction numbers: OpCode.cs and Applets/Hopper/VM/OpCodes.asm say the same.</summary>
public class OpCodeTests
{
    private static string Asm => File.ReadAllText(TestPaths.Repo("Applets/Hopper/VM/OpCodes.asm"));

    private static Dictionary<string, ushort> AsmEnum(string name, ushort extended)
    {
        var enumBody = Asm[Asm.IndexOf("enum " + name + "\n", StringComparison.Ordinal)..];
        enumBody = enumBody[..enumBody.IndexOf('}')];
        return Regex.Matches(enumBody, @"(\w+)\s*=\s*0x([0-9A-F]+)")
            .ToDictionary(m => m.Groups[1].Value, m => (ushort)(Convert.ToUInt16(m.Groups[2].Value, 16) | extended));
    }

    [Fact]
    public void TheVmHasEveryOpCodeWithItsNumber()
    {
        // OpCode's members, and ExtOpCode's (behind EXT) as 0x100 + their number
        var asm = AsmEnum("OpCode", 0).Concat(AsmEnum("ExtOpCode", 0x100)).ToDictionary(kv => kv.Key, kv => kv.Value);
        var cs = Enum.GetValues<OpCode>().ToDictionary(o => o.ToString(), o => (ushort)o);
        Assert.Equal(cs.OrderBy(kv => kv.Key), asm.OrderBy(kv => kv.Key));
    }

    [Fact]
    public void EveryOpCodeIsEven() =>
        Assert.All(Enum.GetValues<OpCode>(), o => Assert.Equal(0, (ushort)o % 2));

    [Fact]
    public void AnExtendedInstructionIsEXTThenItsNumber()
    {
        var result = Hasm.Assemble(".MAIN\n    ENTER 0\n    PUSHI0\n    PUSHI0\n    PUSHI1\n    PUSHI0\n    ADDL\n    DROP2\n    RET 0\n");
        Assert.True(result.Success, string.Join("\n", result.Messages));
        Assert.Equal(new byte[] { (byte)OpCode.EXT, (byte)((ushort)OpCode.ADDL & 0xFF) }, result.Program!.Image[6..8]);
        Assert.Equal(2, OpCodes.SizeOf(OpCode.ADDL));
        Assert.Equal(5, OpCodes.SizeOf(OpCode.JLELI));
    }

    [Fact]
    public void TheServicesAreTheVmsTable()
    {
        string services = File.ReadAllText(TestPaths.Repo("Applets/Hopper/VM/Services.asm"));
        var table = services[services.IndexOf("serviceTable = {", StringComparison.Ordinal)..];
        table = table[(table.IndexOf('{') + 1)..table.IndexOf('}')];
        // the float part's service is hvmf's (#ifdef FLOAT): every line but the directives
        table = string.Join("\n", table.Split('\n').Where(l => !l.TrimStart().StartsWith('#')));
        var names = table.Split(',').Select(n => n.Trim()).Where(n => n.Length > 0).ToArray();
        var cs = Enum.GetValues<Service>().OrderBy(s => (byte)s).Select(s => s.ToString().ToLowerInvariant()).ToArray();
        Assert.Equal(cs, names.Select(n => n.ToLowerInvariant()));
        Assert.Contains($"serviceCount  = {names.Length};", services);
    }
}
