namespace Hopper6502.Bios.Tests;

/// <summary>
/// A disk error: the BIOS records why (Address.DiskError) and /bin/diskerr prints it, for the
/// card's own failures with the command, sector and the card's status and error registers.
/// </summary>
public class DiskErrorTests
{
    private static BiosMachine Board()
    {
        var m = new BiosMachine(boot: false).WithCommands();
        m.Disk.Write("bin/diskerr", Builds.Applet("Commands/diskerr.asm").Image, true);
        m.Boot();
        return m;
    }

    [Fact]
    public void NoneSinceReset()
    {
        var m = Board();
        Assert.Equal("no disk error since reset\n", m.Command("diskerr").Replace("\r", ""));
    }

    [Fact]
    public void ACardThatIsLateToShowBusyWorks()
    {
        // a real card may go on showing "ready" for a moment after a command or a written
        // sector before it shows BSY or DRQ: the BIOS must wait for DRQ, not look once
        var m = Board();
        m.Sbc.Card.LateCycles = 20;                       // then busy for a while, as the real card was
        m.Sbc.Card.BusyCyclesPerSector = 3000;
        string ls = m.Command("ls /bin");
        Assert.DoesNotContain("disk error", ls);
        Assert.Contains("diskerr", ls);
        Assert.DoesNotContain("disk error", m.Command("cp /bin/ls copy"));
        Assert.DoesNotContain("disk error", m.Command("cp copy copy2"));
        Assert.Equal(m.Disk.Read("bin/ls"), m.Disk.Read("copy2"));
        Assert.Equal("no disk error since reset\n", m.Command("diskerr").Replace("\r", ""));
    }

    [Fact]
    public void ACardErrorIsRecorded()
    {
        var m = Board();
        m.Sbc.Card.FailNext = 0x40;                       // uncorrectable data
        Assert.Contains("disk error", m.Command("ls /bin"));
        string text = m.Command("diskerr").Replace("\r", "");
        Assert.Matches(@"^card error, cmd (20|30), sector [0-9A-F]{4}, status 51, error 40\n$", text);
    }

    [Fact]
    public void ABusyCardIsRecorded()
    {
        var m = Board();
        m.Sbc.Card.StuckBusy = true;
        Assert.Contains("disk error", m.Command("ls /bin", 400_000_000));
        m.Sbc.Card.StuckBusy = false;
        string text = m.Command("diskerr").Replace("\r", "");
        Assert.Matches(@"^busy, cmd (20|30), sector [0-9A-F]{4}, status 80, error 00\n$", text);
    }
}
