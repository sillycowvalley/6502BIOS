namespace Hopper6502.Asm.Tests;

/// <summary><c>const byte[] name = embed "File" at origin;</c>: a program assembled to run elsewhere, kept as data.</summary>
public class EmbedTests
{
    private const string Driver =
        "program Driver\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n" +
        " const string Text = \"HI\";\n" +
        "Hopper() noopt\n{\n JMP one\n JMP two\n}\n" +
        "one() noopt\n{\n LDA #(Text % 256)\n}\n" +
        "two() noopt\n{\n LDA #(Text / 256)\n}\n}\n";

    private static AssemblyResult Main(string embed = "embed \"Driver\" at 0x0B06") =>
        Source.Assemble(
            "program Main\n{\n#define CPU_65C02S\n#define HOPPER_BIOS_APPLET\n" +
            $" const byte[] driver = {embed};\n" +
            "Hopper()\n{\n LDA driver\n}\n}\n",
            ("Driver", Driver));

    [Fact]
    public void TheEmbeddedProgramRunsAtItsOriginAndFollowsItsLength()
    {
        var result = Main();
        Assert.True(result.Success, string.Join("\n", result.Messages));
        int at = result.Symbols["Main.driver"];
        int length = result.Memory[at] + 256 * result.Memory[at + 1];
        byte[] image = result.Memory[(at + 2)..(at + 2 + length)];

        // the driver on its own, at 0x0B06: the same bytes
        var alone = Assembler.Assemble(Source.PathOf("Driver.asm"), new AssemblerOptions
        {
            ReadFile = p => p == Source.PathOf("Driver.asm") ? Driver : null,
            Origin = 0x0B06,
        });
        Assert.True(alone.Success, string.Join("\n", alone.Messages));
        Assert.Equal(0x0B06, alone.Origin);
        Assert.Equal(Source.Hex(alone.Image), Source.Hex(image));

        // the jump table at its start points into it, and its string is there too
        Assert.Equal(0x4C, image[0]);
        Assert.Equal(alone.Symbols["Driver.one"], image[1] + 256 * image[2]);
        Assert.Equal(alone.Symbols["Driver.two"], image[4] + 256 * image[5]);
        Assert.InRange(alone.Symbols["Driver.Text"], 0x0B06, 0x0B06 + length - 1);
    }

    [Fact]
    public void AnErrorInTheEmbeddedProgramIsReported()
    {
        var result = Source.Assemble(
            "program Main\n{\n#define HOPPER_BIOS_APPLET\n const byte[] driver = embed \"Driver\" at 0x0B06;\nHopper()\n{\n}\n}\n",
            ("Driver", Driver.Replace("JMP two", "JMP three")));
        var error = Source.FirstError(result);
        Assert.Contains("embed \"Driver\"", error.Text);
        Assert.Contains("three", error.Text);
    }

    [Fact]
    public void TheEmbeddedProgramMustBeAnApplet()
    {
        var result = Source.Assemble(
            "program Main\n{\n#define HOPPER_BIOS_APPLET\n const byte[] driver = embed \"Driver\" at 0x0B06;\nHopper()\n{\n}\n}\n",
            ("Driver", Driver.Replace("#define HOPPER_BIOS_APPLET\n", "")));
        Assert.Contains("HOPPER_BIOS_APPLET", Source.FirstError(result).Text);
    }

    [Fact]
    public void TheAddressMustBeANumber()
    {
        Assert.Contains("number", Source.FirstError(Main("embed \"Driver\" at origin")).Text);
    }
}
