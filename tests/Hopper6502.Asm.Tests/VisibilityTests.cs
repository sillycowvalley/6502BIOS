namespace Hopper6502.Asm.Tests;

/// <summary>Hopper's rule: lower-case members are private to their unit and the units it names as friends.</summary>
public class VisibilityTests
{
    private static AssemblyResult Build(string body, string lib) =>
        Source.Assemble(
            "program P\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\nuses \"Lib\"\nHopper()\n{\n" + body + "\n}\n}",
            ("Lib", "unit Lib\n{\n" + lib + "\n}"));

    private const string Lib = "const byte limit = 7; const byte Limit = 8; helper() { INX INX INX INX } Helper() { helper(); LDA #limit }";

    [Fact]
    public void PublicMembersAndPrivateUseInsideTheUnit()
    {
        Assert.True(Build("Lib.Helper(); LDA #Lib.Limit LDA #Limit", Lib).Success);
    }

    [Theory]
    [InlineData("Lib.helper();", "'Lib.helper' is private")]
    [InlineData("LDA #Lib.limit", "'Lib.limit' is private")]
    [InlineData("LDA #(Lib.limit + 1)", "'Lib.limit' is private")]
    [InlineData("helper();", "'Lib.helper' is private")] // Hopper says 'not defined': it looks for unqualified private names only in the current unit
    public void PrivateMembersOfAnotherUnitAreErrors(string body, string message)
    {
        var error = Source.FirstError(Build(body, Lib));
        Assert.Contains(message, error.Text);
        Assert.Equal(Source.PathOf("Main.asm"), error.Path);
        Assert.Equal(8, error.Line);
    }

    [Fact]
    public void FriendsMayUsePrivateMembers()
    {
        Assert.True(Build("Lib.helper(); LDA #Lib.limit", "friend P;\n" + Lib).Success);
    }

    [Fact]
    public void FriendsMustQualifyPrivateNames()
    {
        var error = Source.FirstError(Build("LDA #limit", "friend P;\n" + Lib));
        Assert.Contains("a friend must write 'Lib.limit'", error.Text);
    }

    [Fact]
    public void FriendshipGoesOneWay()
    {
        // Lib names P as a friend: P may use Lib's private members, not the other way round
        var result = Source.Assemble(
            "program P\n{\n#define HOPPER_BIOS_APPLET\nuses \"Lib\"\nconst byte secret = 1;\nHopper() { Lib.Get(); }\n}",
            ("Lib", "unit Lib\n{\nfriend P;\nGet() { LDA #P.secret }\n}"));
        Assert.Contains("'P.secret' is private", Source.FirstError(result).Text);
    }

    [Fact]
    public void EnumMembersAreNotChecked()
    {
        // as in Hopper, which checks constants and methods only
        Assert.True(Build("LDA #Lib.mode.fast", "enum mode { slow, fast }").Success);
    }

    [Fact]
    public void OnlyMethodsThatAreUsedAreChecked()
    {
        // 65asm assembles only the methods that are called
        Assert.True(Build("NOP", "Unused() { LDA #Other.secret } ").Success);
    }
}
