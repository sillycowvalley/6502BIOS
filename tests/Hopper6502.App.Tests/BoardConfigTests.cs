namespace Hopper6502.IdeTests;

public class BoardConfigTests
{
    [Theory]
    [InlineData(0xE000, 0, 56)]   // the 8K BIOS: the 56K CPLD image
    [InlineData(0xC000, 0, 48)]   // the 16K Universal BIOS: 48K
    [InlineData(0x8000, 0, 32)]
    [InlineData(0xF000, 0, 56)]
    [InlineData(0xC000, 32, 32)]  // chosen sizes are kept when the ROM fits
    [InlineData(0xE000, 48, 48)]
    [InlineData(0xC000, 56, 48)]  // ...and made smaller when it does not
    [InlineData(0x8000, 56, 32)]
    public void RamFollowsTheRom(int origin, int chosen, int expected) =>
        Assert.Equal(expected, BoardConfig.RamFor(origin, chosen));

    [Fact]
    public void Description() => Assert.Equal("48K RAM, ROM 0xC000-0xFFFF", BoardConfig.Describe(48, 0xC000));
}
