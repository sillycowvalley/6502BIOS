using Hopper6502.Emu;

namespace Hopper6502.Bios.Tests;

/// <summary>One BIOS for v2 and v3: on the v3 board it never touches the cards on its own.</summary>
public class CardWindowTests
{
    /// <summary>A card at every word, which logs every access.</summary>
    private sealed class Witness : ISlotCard
    {
        public List<string> Log { get; } = new();

        public bool Answers(ushort address) => true;

        public ushort Read(ushort address)
        {
            Log.Add($"R{address:X4}");
            return 0xFFFF;
        }

        public void Write(ushort address, ushort value) => Log.Add($"W{address:X4}={value:X4}");

        public void Reset() { }
    }

    [Fact]
    public void TheImageLeavesTheWindowEmpty()
    {
        var bios = Builds.Bios();
        Assert.All(bios.Image[..CardSlots.WindowSize], b => Assert.Equal(bios.Image[0], b));
        int reset = bios.Image[0x1FFC] | bios.Image[0x1FFD] << 8;
        Assert.True(reset >= CardSlots.WindowBase + CardSlots.WindowSize);
    }

    [Fact]
    public void BootAndVerLeaveTheCardsAlone()
    {
        var witness = new Witness();
        var slots = new CardSlots();
        slots.Cards.Add(witness);
        var m = new BiosMachine(boot: false, slots: slots);
        m.Disk.Write("bin/ver", Builds.Applet("Commands/ver.asm").Image, true);
        Assert.Contains("memory 54526 bytes free\n", m.Boot());
        Assert.Contains("BIOS 1.", m.Command("ver"));
        Assert.Empty(witness.Log);
    }
}
