namespace Hopper6502.Bios.Tests;
public class ScratchDump
{
    [Theory]
    [InlineData("sieve.c")]
    [InlineData("mandel.c")]
    public void Dump(string sample)
    {
        string name = Path.GetFileNameWithoutExtension(sample);
        var m = CcaTests.Card(TestPaths.Repo(Path.Combine("Applets", "C", "Samples", sample)));
        m.Command("cca " + name, 8_000_000_000);
        File.WriteAllBytes("/tmp/claude-0/s/800005897487/scratchpad/" + name + ".asm", m.Disk.Read("c/" + name + ".asm"));
    }
}
