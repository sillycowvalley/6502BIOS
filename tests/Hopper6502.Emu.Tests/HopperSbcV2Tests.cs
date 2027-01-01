using System.Text;
using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The v2 board: decode, the ROM copied to RAM and switched off by PB7, write protection, wait states, IRQ, no card detect.</summary>
public class HopperSbcV2Tests
{
    /// <summary>An 8K ROM with code at 0xE000 and the given vectors.</summary>
    private static byte[] Rom(byte[] code, ushort irq = 0xE000)
    {
        var rom = new byte[0x2000];
        Array.Fill(rom, (byte)0xEA);
        code.CopyTo(rom, 0);
        rom[0x1FFA] = 0x00; rom[0x1FFB] = 0xE0;
        rom[0x1FFC] = 0x00; rom[0x1FFD] = 0xE0;
        rom[0x1FFE] = (byte)irq; rom[0x1FFF] = (byte)(irq >> 8);
        return rom;
    }

    private static HopperSbcV2 Boot(byte[] code, long clockHz = 14_000_000, ushort irq = 0xE000)
    {
        var sbc = new HopperSbcV2(clockHz, cardSectors: 64);
        sbc.LoadRom(Rom(code, irq), 0xE000);
        sbc.Reset();
        return sbc;
    }

    [Fact]
    public void NameModelAndMap()
    {
        var sbc = new HopperSbcV2();
        Assert.Equal("Hopper 6502 SBC v2", sbc.Name);
        Assert.Equal(0xE000, sbc.RomStart);
        Assert.Equal(14_745_600, sbc.ClockHz);                     // the 14.7456 MHz can
        Assert.Equal(new WaitCounts(4, 3, 2, 4), sbc.Counts);
        Assert.Equal(new WaitCounts(5, 3, 2, 2), new HopperSbcV2(8_000_000, fastJumper: false).Counts);
        Assert.False(sbc.FirstRiseCounted);                          // 14.7456 MHz: the slowest corner
        Assert.True(new HopperSbcV2(8_000_000).FirstRiseCounted);
    }

    [Fact]
    public void RomMustSitAtTheTop()
    {
        var sbc = new HopperSbcV2();
        Assert.Throws<ArgumentException>(() => sbc.LoadRom(new byte[0x4000], 0xC000));
    }

    [Fact]
    public void RamFillsTheWholeMapApartFromIoAndRom()
    {
        var sbc = new HopperSbcV2();
        sbc.Reset();
        foreach (ushort a in new ushort[] { 0x0000, 0x00DF, 0x0100, 0x7FFF, 0x8000, 0xDFFF })
        {
            sbc.Write(a, 0x5A);
            Assert.Equal(0x5A, sbc.Read(a));
        }
        byte under = sbc.PeekRam(0x00E5);
        sbc.Write(0x00E5, 0x77);                                     // the CF's LBA 2 register, not RAM
        Assert.Equal(0x77, sbc.Card.Lba2);
        Assert.Equal(under, sbc.PeekRam(0x00E5));
    }

    [Fact]
    public void RomIsReadAtResetAndWritesGoToTheRamUnderneath()
    {
        var sbc = Boot(new byte[] { 0xDB });
        Assert.True(sbc.RomEnabled);
        Assert.Equal(0xDB, sbc.Read(0xE000));
        sbc.Write(0xE000, 0x42);
        Assert.Equal(0xDB, sbc.Read(0xE000));                        // still the ROM
        Assert.Equal(0x42, sbc.PeekRam(0xE000));                     // the RAM took the write
    }

    [Fact]
    public void BootCopySwitchesTheRomOffAndProtectsTheCopy()
    {
        byte[] code =
        {
            0x64, 0x10,             // E000 STZ $10
            0xA9, 0xE0, 0x85, 0x11, // E002 LDA #$E0 : STA $11
            0xA0, 0x00,             // E006 LDY #0
            0xB1, 0x10,             // E008 LDA ($10),Y
            0x91, 0x10,             // E00A STA ($10),Y
            0xC8,                   // E00C INY
            0xD0, 0xF9,             // E00D BNE $E008
            0xE6, 0x11,             // E00F INC $11
            0xD0, 0xF5,             // E011 BNE $E008
            0xA9, 0x80,             // E013 LDA #$80
            0x85, 0xF0,             // E015 STA ORB    PB7 latch high
            0x85, 0xF2,             // E017 STA DDRB   PB7 an output: ROM off
            0xEE, 0x00, 0xF0,       // E019 INC $F000  (write-protected: no change)
            0xDB,                   // E01C STP
        };
        var sbc = Boot(code);
        sbc.Rom[0x1000] = 0x33;                                      // 0xF000
        Assert.Equal(RunResult.Stopped, sbc.RunCycles(2_000_000));
        Assert.False(sbc.RomEnabled);
        Assert.Equal(0x33, sbc.Read(0xF000));
        Assert.Equal(0x33, sbc.PeekRam(0xF000));
        Assert.Equal(sbc.Rom, Enumerable.Range(0xE000, 0x2000).Select(a => sbc.PeekRam((ushort)a)));

        sbc.Rom[0x1000] = 0x44;                                      // reset brings the ROM back
        sbc.Reset();
        Assert.True(sbc.RomEnabled);
        Assert.Equal(0x44, sbc.Read(0xF000));
    }

    [Fact]
    public void Pb7DrivenLowKeepsTheRom()
    {
        var sbc = Boot(new byte[] { 0xA9, 0x80, 0x85, 0xF2, 0xDB });  // PB7 an output, latch low
        sbc.RunCycles(100);
        Assert.True(sbc.RomEnabled);
    }

    [Theory]
    // LDA zp from RAM: the read follows a RAM cycle. 14 MHz: W (the first rise is missed at the slowest corner).
    [InlineData(14_000_000, true, 0xE0, 3 + 4)]   // the CF
    [InlineData(14_000_000, true, 0xE8, 3 + 3)]   // the UART
    [InlineData(14_000_000, true, 0xF0, 3 + 2)]   // the VIA
    [InlineData(14_000_000, true, 0x80, 3)]       // RAM: none
    // 8 MHz: GAL 2 sees the first rise, so W - 1
    [InlineData(8_000_000, true, 0xE0, 3 + 3)]
    [InlineData(8_000_000, true, 0xE8, 3 + 2)]
    [InlineData(8_000_000, true, 0xF0, 3 + 1)]
    [InlineData(8_000_000, false, 0xE0, 3 + 4)]   // FAST open: CF 5 rises
    [InlineData(8_000_000, false, 0xE8, 3 + 2)]
    [InlineData(8_000_000, false, 0xF0, 3 + 1)]
    public void WaitStatesPerAccess(long clockHz, bool fastJumper, byte operand, int expected)
    {
        var sbc = new HopperSbcV2(clockHz, fastJumper: fastJumper);
        sbc.LoadRam(new byte[] { 0xA5, operand }, 0x0200);
        sbc.Reset();
        sbc.Cpu.PC = 0x0200;
        Assert.Equal(expected, sbc.Step());
    }

    [Theory]
    [InlineData(14_000_000, true, 2 + 4 + 4)]
    [InlineData(8_000_000, true, 2 + 4 + 4)]
    [InlineData(8_000_000, false, 2 + 2 + 2)]
    public void BackToBackRomCyclesEachWaitTheFullCount(long clockHz, bool fastJumper, int expected)
    {
        // NOP from the ROM: its fetch follows the reset vector's read, its second cycle the fetch
        var sbc = new HopperSbcV2(clockHz, cardSectors: 64, fastJumper);
        sbc.LoadRom(Rom(new byte[] { 0xEA, 0xDB }), 0xE000);
        sbc.Reset();
        long before = sbc.Cycles;
        Assert.Equal(expected, sbc.Step());
        Assert.Equal(before + expected, sbc.Cycles);
    }

    [Theory]
    [InlineData(14_000_000, 5 + 2 + 2 + 2)]
    [InlineData(8_000_000, 5 + 1 + 2 + 2)]
    public void ReadModifyWriteOnTheViaWaitsOnEachOfItsThreeCycles(long clockHz, int expected)
    {
        // INC zp: the read follows the operand fetch from RAM, the second read and the write are back to back
        var sbc = new HopperSbcV2(clockHz);
        sbc.LoadRam(new byte[] { 0xE6, 0xF3 }, 0x0200);              // INC DDRA
        sbc.Reset();
        sbc.Cpu.PC = 0x0200;
        Assert.Equal(expected, sbc.Step());
        Assert.Equal(1, sbc.Via.A.Direction);
    }

    [Fact]
    public void WaitsAreCountedInTheCyclesAndTheDevicesSeeThem()
    {
        var sbc = new HopperSbcV2();
        sbc.LoadRam(new byte[] { 0xA5, 0xE7, 0xA5, 0xE7 }, 0x0200);  // LDA CF status, twice
        sbc.Reset();
        sbc.Cpu.PC = 0x0200;
        long start = sbc.Cycles, waits = sbc.WaitCycles;
        sbc.Step();
        sbc.Step();
        Assert.Equal(8, sbc.WaitCycles - waits);
        Assert.Equal(14, sbc.Cycles - start);
        Assert.Equal(TimeSpan.FromSeconds(sbc.Cycles / 14_745_600.0), sbc.ElapsedTime);
    }

    [Fact]
    public void TheJumperAndTheFirstRiseCanBeChanged()
    {
        var sbc = new HopperSbcV2 { FastJumper = false, FirstRiseCounted = true };
        sbc.LoadRam(new byte[] { 0xA5, 0xE0 }, 0x0200);
        sbc.Reset();
        sbc.Cpu.PC = 0x0200;
        Assert.Equal(3 + 4, sbc.Step());
    }

    /// <summary>
    /// The boot test ROM the board was simulated with (Boards/HopperSBCv2/BootTest.hex): its run to
    /// STP takes as many cycles, waits included, as in TTLSim's simulation of the capture (bus
    /// cycles completed plus cycles RDY held, from the CPU model's trace).
    /// </summary>
    [Theory]
    [InlineData(14_000_000, true, 131_366 + 361_064)]
    [InlineData(16_000_000, true, 131_366 + 361_064)]
    [InlineData(8_000_000, true, 131_366 + 336_450)]
    [InlineData(8_000_000, false, 131_366 + 155_924)]
    public void BootTestRomTakesTheCyclesTtlSimSimulated(long clockHz, bool fastJumper, long expected)
    {
        var sbc = new HopperSbcV2(clockHz, cardSectors: 64, fastJumper);
        sbc.LoadRom(BootTestRom(), 0xE000);
        long start = sbc.Cycles;
        sbc.Reset();
        Assert.Equal(RunResult.Stopped, sbc.RunCycles(1_000_000));
        Assert.Equal(expected, sbc.Cycles - start);
        Assert.False(sbc.RomEnabled);
        Assert.Equal(0x13, sbc.Read(0xE100));                        // the write-protected copy kept the ROM's byte
        Assert.Equal(0xA5, sbc.PeekRam(0x0011));                     // the UART's scratch register read back
        Assert.Equal(0x80, sbc.PeekRam(0x0012));                     // the VIA's DDRB read back
    }

    private static byte[] BootTestRom() => RomImage("BootTest.hex");

    private static byte[] RomImage(string name)
    {
        string dir = AppContext.BaseDirectory;
        while (!File.Exists(Path.Combine(dir, "Boards", "HopperSBCv2", name))) dir = Path.GetDirectoryName(dir)!;
        var rom = new byte[0x2000];
        Array.Fill(rom, (byte)0xFF);
        foreach (string line in File.ReadAllLines(Path.Combine(dir, "Boards", "HopperSBCv2", name)))
        {
            if (line.Length < 11 || line[0] != ':' || line.Substring(7, 2) != "00") continue;
            int count = Convert.ToInt32(line.Substring(1, 2), 16), address = Convert.ToInt32(line.Substring(3, 4), 16);
            for (int i = 0; i < count; i++) rom[(address + i) & 0x1FFF] = Convert.ToByte(line.Substring(9 + 2 * i, 2), 16);
        }
        return rom;
    }

    [Fact]
    public void NoCardDetectPb6IsAFreePin()
    {
        var sbc = new HopperSbcV2();
        sbc.Reset();
        sbc.CardInserted = false;
        Assert.Equal(0x40, sbc.Read(0x00F0) & 0x40);                 // nothing on PB6: a free input
        sbc.Write(0x00F2, 0x40);                                     // PB6 an output, driven low
        Assert.Equal(0, sbc.Read(0x00F0) & 0x40);
        Assert.Equal(0, sbc.Read(0x00F0) & HopperSbcV2.RomOffPin);   // the pull-down
    }

    [Fact]
    public void TheResetButtonDoesNotResetTheUart()
    {
        var sbc = new HopperSbcV2();
        sbc.Reset();
        sbc.Write(0x00EF, 0x5A);                                     // the scratch register
        sbc.Reset();
        Assert.Equal(0x5A, sbc.Read(0x00EF));                        // MR is tied low
        sbc.PowerCycle();
        Assert.Equal(0, sbc.Read(0x00EF));
    }

    [Fact]
    public void WithoutACardTheRegistersReadFF()
    {
        var sbc = new HopperSbcV2(cardSectors: 16) { CardInserted = false };
        sbc.Reset();
        Assert.Equal(0xFF, sbc.Read(0x00E7));
        Assert.Equal(0xFF, sbc.Peek(0x00E7));
        sbc.Write(0x00E3, 5);
        Assert.Equal(1, sbc.Card.Lba0);                              // the write went nowhere
        sbc.CardInserted = true;
        Assert.Equal(CompactFlash.StatusReady | CompactFlash.StatusSeek, sbc.Read(0x00E7));
    }

    [Fact]
    public void UartPrintsThroughTheBoard()
    {
        byte[] code =
        {
            0xA9, 0x80, 0x85, 0xEB, // E000 LCR = DLAB
            0xA9, 0x01, 0x85, 0xE8, // E004 DLL = 1
            0x64, 0xE9,             // E008 DLM = 0
            0xA9, 0x03, 0x85, 0xEB, // E00A LCR = 8N1
            0xA9, 0x07, 0x85, 0xEA, // E00E FCR = FIFOs on, cleared
            0xA9, (byte)'O', 0x85, 0xE8, // E012 THR = 'O'
            0xA9, (byte)'K', 0x85, 0xE8, // E016 THR = 'K'
            0xA5, 0xED,             // E01A LDA LSR
            0x29, 0x40,             // E01C AND #TEMT
            0xF0, 0xFA,             // E01E BEQ $E01A
            0xDB,                   // E020 STP
        };
        var sbc = Boot(code);
        var output = new StringBuilder();
        sbc.Transmitted += b => output.Append((char)b);
        Assert.Equal(RunResult.Stopped, sbc.RunCycles(100_000));
        Assert.Equal("OK", output.ToString());
        Assert.InRange(sbc.Cycles, 2 * 1215, 4 * 1215);              // two characters at 115200
    }

    [Fact]
    public void UartAndViaShareTheIrqLine()
    {
        byte[] code =
        {
            0xA9, 0x80, 0x85, 0xEB, 0xA9, 0x01, 0x85, 0xE8, 0x64, 0xE9, 0xA9, 0x03, 0x85, 0xEB, // 115200 8N1
            0xA9, 0x22, 0x85, 0xEC, // E00E MCR = RTS + auto flow
            0xA9, 0x01, 0x85, 0xE9, // E012 IER = received data
            0x58,                   // E016 CLI
            0xCB,                   // E017 WAI
            0x80, 0xFD,             // E018 BRA $E017
            0x48,                   // E01A ISR: PHA
            0xA5, 0xE8,             // E01B LDA RBR
            0x85, 0xE8,             // E01D STA THR  echo
            0x68,                   // E01F PLA
            0x40,                   // E020 RTI
        };
        var sbc = Boot(code, irq: 0xE01A);
        var output = new StringBuilder();
        sbc.Transmitted += b => output.Append((char)b);
        sbc.Receive("hi");
        sbc.RunCycles(20_000);
        Assert.Equal("hi", output.ToString());
        Assert.Equal(0, sbc.Serial.PendingCount);
    }

    [Fact]
    public void CardSectorThroughTheBoard()
    {
        var sbc = new HopperSbcV2(cardSectors: 16);
        sbc.Reset();
        for (int i = 0; i < 512; i++) sbc.Card.Image[3 * 512 + i] = (byte)(i * 3);
        sbc.Write(0x00E1, 0x01);
        sbc.Write(0x00E7, CompactFlash.CmdSetFeatures);
        sbc.Write(0x00E2, 1);
        sbc.Write(0x00E3, 3);
        sbc.Write(0x00E4, 0);
        sbc.Write(0x00E5, 0);
        sbc.Write(0x00E6, 0xE0);
        sbc.Write(0x00E7, CompactFlash.CmdReadSectors);
        Assert.Equal(CompactFlash.StatusDrq, sbc.Peek(0x00E7) & CompactFlash.StatusDrq);
        Assert.Equal(0xFF, sbc.Peek(0x00E0));                         // peeking data does not move the transfer
        for (int i = 0; i < 512; i++) Assert.Equal((byte)(i * 3), sbc.Read(0x00E0));
    }

    [Fact]
    public void PowerCycleRefillsRamAndKeepsRomAndCard()
    {
        var sbc = Boot(new byte[] { 0xDB });
        sbc.Write(0x1234, 0x99);
        sbc.Card.Image[100] = 0x55;
        sbc.PowerCycle();
        Assert.Equal(new HopperSbcV2().PeekRam(0x1234), sbc.Read(0x1234));   // the power-on noise again
        Assert.Equal(0xDB, sbc.Read(0xE000));
        Assert.Equal(0x55, sbc.Card.Image[100]);
    }

    [Fact]
    public void RamHoldsNoiseAtPowerOnAndTheResetButtonKeepsIt()
    {
        var sbc = Boot(new byte[] { 0xDB });
        var a = new HopperSbcV2();
        int zeros = 0;
        for (int i = 0x0100; i < 0x1100; i++) if (a.PeekRam((ushort)i) == 0) zeros++;
        Assert.InRange(zeros, 1, 64);                                // about 16 of 4096 by chance
        Assert.Equal(HopperBoard.DefaultRamSeed, a.RamSeed);
        Assert.Equal(a.PeekRam(0x4000), new HopperSbcV2().PeekRam(0x4000));   // the same seed, the same noise
        sbc.Write(0x1234, 0x99);
        sbc.Reset();
        Assert.Equal(0x99, sbc.Read(0x1234));                        // the reset button leaves RAM as it is
        sbc.RamSeed = 0;                                             // RAM powered again, from zero
        Assert.Equal(0, sbc.PeekRam(0x1234));
        sbc.Write(0x1234, 0x99);
        sbc.PowerCycle();
        Assert.Equal(0, sbc.Read(0x1234));
        sbc.RamSeed = 7;
        Assert.NotEqual(a.PeekRam(0x4000) | a.PeekRam(0x4001) << 8 | a.PeekRam(0x4002) << 16,
            sbc.PeekRam(0x4000) | sbc.PeekRam(0x4001) << 8 | sbc.PeekRam(0x4002) << 16);
    }

    [Fact]
    public void PokeWritesWhatTheDebuggerSees()
    {
        var sbc = Boot(new byte[] { 0xDB });
        sbc.Poke(0xE100, 0x12);
        Assert.Equal(0x12, sbc.Rom[0x100]);
        sbc.Poke(0x0300, 0x34);
        Assert.Equal(0x34, sbc.Peek(0x0300));
    }
}
