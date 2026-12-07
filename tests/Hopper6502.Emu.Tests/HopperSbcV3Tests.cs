using System.Text;
using Hopper6502.Emu;

namespace Hopper6502.Emu.Tests;

/// <summary>The v3 board (3.3 V): decode, the BIOS copied from flash and switched off by PB7, write protection, banking, flash, wait states, IRQ, the expansion select.</summary>
public class HopperSbcV3Tests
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

    private static HopperSbcV3 Boot(byte[] code, long clockHz = 8_000_000, ushort irq = 0xE000)
    {
        var sbc = new HopperSbcV3(clockHz);
        sbc.LoadRom(Rom(code, irq), 0xE000);
        sbc.Reset();
        return sbc;
    }

    [Fact]
    public void NameModelAndMap()
    {
        var sbc = new HopperSbcV3();
        Assert.Equal(BoardModel.V3, sbc.Model);
        Assert.Equal("Hopper 6502 SBC v3", sbc.Name);
        Assert.Equal(0xE000, sbc.RomStart);
        Assert.Equal(8_000_000, sbc.ClockHz);
        Assert.Equal(new WaitCounts(5, 3, 2, 2), sbc.Counts);
        Assert.Equal("Hopper 6502 SBC v1", new HopperSbc().Name);
    }

    [Fact]
    public void TheBiosLiesIn0xC000To0xFFFF()
    {
        var sbc = new HopperSbcV3();
        Assert.Throws<ArgumentException>(() => sbc.LoadRom(new byte[0x4000], 0xA000));
        var image = new byte[0x4000];
        image[0] = 0x11;
        image[0x3FFF] = 0x22;
        sbc.LoadRom(image, 0xC000);                                   // the banked part and the fixed 8K
        Assert.Equal(0x11, sbc.Flash.Data[0x0C000]);
        Assert.Equal(0x22, sbc.Flash.Data[0x0FFFF]);
    }

    [Fact]
    public void RamFillsTheWholeMapApartFromIoAndRom()
    {
        var sbc = new HopperSbcV3();
        sbc.Reset();
        sbc.Write(HopperSbcV3.BankRegister, HopperSbcV3.NormalBank);
        foreach (ushort a in new ushort[] { 0x0000, 0x00DE, 0x0100, 0x7FFF, 0x8000, 0xBFFF, 0xC000, 0xDFFF })
        {
            sbc.Write(a, 0x5A);
            Assert.Equal(0x5A, sbc.Read(a));
        }
        sbc.Write(0x00E5, 0x77);                                     // the expansion select, not RAM
        Assert.Equal(0xFF, sbc.Read(0x00E5));
        Assert.Equal(0, sbc.PeekRam(0x00E5));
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
        sbc.Flash.Data[0xF000] = 0x33;
        Assert.Equal(RunResult.Stopped, sbc.RunCycles(2_000_000));
        Assert.False(sbc.RomEnabled);
        Assert.Equal(0x33, sbc.Read(0xF000));
        Assert.Equal(0x33, sbc.PeekRam(0xF000));
        Assert.Equal(sbc.Flash.Data.Skip(0xE000).Take(0x2000), Enumerable.Range(0xE000, 0x2000).Select(a => sbc.PeekRam((ushort)a)));

        sbc.Flash.Data[0xF000] = 0x44;                               // reset brings the flash back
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
    // LDA zp from RAM: the read follows a RAM cycle, and the counter sees its first rise: W - 1
    [InlineData(0xE0, 3 + 4)]   // the CF
    [InlineData(0xE8, 3 + 2)]   // the UART
    [InlineData(0xF0, 3 + 1)]   // the VIA
    [InlineData(0xDF, 3)]       // the bank register: none
    [InlineData(0x80, 3)]       // RAM: none
    public void WaitStatesPerAccess(byte operand, int expected)
    {
        var sbc = new HopperSbcV3();
        sbc.LoadRam(new byte[] { 0xA5, operand }, 0x0200);
        sbc.Reset();
        sbc.Cpu.PC = 0x0200;
        Assert.Equal(expected, sbc.Step());
    }

    [Fact]
    public void BackToBackFlashCyclesEachWaitTheFullCount()
    {
        // NOP from the flash: its fetch follows the reset vector's read, its second cycle the fetch
        var sbc = new HopperSbcV3();
        sbc.LoadRom(Rom(new byte[] { 0xEA, 0xDB }), 0xE000);
        sbc.Reset();
        long before = sbc.Cycles;
        Assert.Equal(2 + 2 + 2, sbc.Step());
        Assert.Equal(before + 6, sbc.Cycles);
    }

    [Fact]
    public void ReadModifyWriteOnTheViaWaitsOnEachOfItsThreeCycles()
    {
        // INC zp: the read follows the operand fetch from RAM, the second read and the write are back to back
        var sbc = new HopperSbcV3();
        sbc.LoadRam(new byte[] { 0xE6, 0xF3 }, 0x0200);              // INC DDRA
        sbc.Reset();
        sbc.Cpu.PC = 0x0200;
        Assert.Equal(5 + 1 + 2 + 2, sbc.Step());
        Assert.Equal(1, sbc.Via.A.Direction);
    }

    [Fact]
    public void WaitsAreCountedInTheCyclesAndTheDevicesSeeThem()
    {
        var sbc = new HopperSbcV3();
        sbc.LoadRam(new byte[] { 0xA5, 0xE7, 0xA5, 0xE7 }, 0x0200);  // LDA expansion register 7, twice
        sbc.Reset();
        sbc.Cpu.PC = 0x0200;
        long start = sbc.Cycles, waits = sbc.WaitCycles;
        sbc.Step();
        sbc.Step();
        Assert.Equal(8, sbc.WaitCycles - waits);
        Assert.Equal(14, sbc.Cycles - start);
        Assert.Equal(TimeSpan.FromSeconds(sbc.Cycles / 8e6), sbc.ElapsedTime);
    }

    /// <summary>
    /// The boot test ROM (Boards/HopperSBCv2/BootTest.hex), from the flash: it copies itself to RAM,
    /// switches the flash off, checks the write protection, the UART and the VIA, and stops. (Its
    /// cycle count is compared with TTLSim's once the 3.3 V capture is simulated.)
    /// </summary>
    [Fact]
    public void BootTestRomRuns()
    {
        var sbc = new HopperSbcV3();
        sbc.LoadRom(BootTestRom(), 0xE000);
        sbc.Reset();
        Assert.Equal(RunResult.Stopped, sbc.RunCycles(1_000_000));
        Assert.False(sbc.RomEnabled);
        Assert.Equal(0x13, sbc.Read(0xE100));                        // the write-protected copy kept the ROM's byte
        Assert.Equal(0xA5, sbc.PeekRam(0x0011));                     // the UART's scratch register read back
        Assert.Equal(0x80, sbc.PeekRam(0x0012));                     // the VIA's DDRB read back
    }

    private static byte[] BootTestRom()
    {
        string dir = AppContext.BaseDirectory;
        while (!File.Exists(Path.Combine(dir, "Boards", "HopperSBCv2", "BootTest.hex"))) dir = Path.GetDirectoryName(dir)!;
        var rom = new byte[0x2000];
        foreach (string line in File.ReadAllLines(Path.Combine(dir, "Boards", "HopperSBCv2", "BootTest.hex")))
        {
            if (line.Length < 11 || line[0] != ':' || line.Substring(7, 2) != "00") continue;
            int count = Convert.ToInt32(line.Substring(1, 2), 16), address = Convert.ToInt32(line.Substring(3, 4), 16);
            for (int i = 0; i < count; i++) rom[(address + i) & 0x1FFF] = Convert.ToByte(line.Substring(9 + 2 * i, 2), 16);
        }
        return rom;
    }

    [Fact]
    public void Pb7IsPulledDown()
    {
        var sbc = new HopperSbcV3();
        sbc.Reset();
        Assert.Equal(0, sbc.Read(0x00F0) & HopperSbcV3.RomOffPin);
    }

    [Fact]
    public void BankRegisterReadsBackAndResetClearsIt()
    {
        var sbc = new HopperSbcV3();
        sbc.Reset();
        Assert.Equal(0, sbc.Read(HopperSbcV3.BankRegister));
        sbc.Write(HopperSbcV3.BankRegister, 0xFF);
        Assert.Equal(0x7F, sbc.Read(HopperSbcV3.BankRegister));     // seven bits; bit 7 reads 0
        Assert.Equal(0, sbc.PeekRam(HopperSbcV3.BankRegister));      // the RAM under it is never written
        sbc.Reset();
        Assert.Equal(0, sbc.Bank);
    }

    [Fact]
    public void TheWindowShowsEveryRamPage()
    {
        var sbc = new HopperSbcV3();
        sbc.Reset();
        for (int bank = 0; bank < 64; bank++)
        {
            sbc.Write(HopperSbcV3.BankRegister, (byte)bank);
            sbc.Write(0xC123, (byte)(bank + 1));
        }
        for (int bank = 0; bank < 64; bank++)
        {
            Assert.Equal(bank + 1, sbc.PeekPhysical(bank * 0x2000 + 0x123));
        }
        Assert.Equal(1, sbc.Read(0x0123));                           // bank 0 is the first 8K
        sbc.Write(HopperSbcV3.BankRegister, HopperSbcV3.NormalBank);
        sbc.Write(0xC000, 0x66);
        Assert.Equal(0x66, sbc.PeekRam(0xC000));                     // bank 6: the RAM that is there without banking
    }

    [Fact]
    public void TheWindowReadsAndProgramsTheFlash()
    {
        var sbc = new HopperSbcV3();
        sbc.Reset();
        sbc.Flash.Data[0x40000 + 0x10] = 0x5A;                       // flash page 32
        sbc.Write(HopperSbcV3.BankRegister, HopperSbcV3.FlashBank | 32);
        Assert.Equal(0x5A, sbc.Read(0xC010));

        // byte program 0x12 at flash 0x40020: AA to 5555 (page 2), 55 to 2AAA (page 1), A0 to 5555, then the byte
        WriteFlash(sbc, 0x5555, 0xAA);
        WriteFlash(sbc, 0x2AAA, 0x55);
        WriteFlash(sbc, 0x5555, 0xA0);
        WriteFlash(sbc, 0x40020, 0x12);
        Assert.True(sbc.Flash.Busy);
        sbc.LoadRam(new byte[] { 0x80, 0xFE }, 0x0200);              // BRA * while it programs
        sbc.Cpu.PC = 0x0200;
        sbc.RunCycles(200);
        Assert.False(sbc.Flash.Busy);
        sbc.Write(HopperSbcV3.BankRegister, HopperSbcV3.FlashBank | 32);
        Assert.Equal(0x12, sbc.Read(0xC020));
    }

    [Fact]
    public void FlashReadsInTheWindowWait()
    {
        var sbc = new HopperSbcV3();
        sbc.LoadRam(new byte[] { 0xAD, 0x00, 0xC0 }, 0x0200);        // LDA $C000
        sbc.Reset();
        sbc.Write(HopperSbcV3.BankRegister, HopperSbcV3.FlashBank);
        sbc.Cpu.PC = 0x0200;
        Assert.Equal(4 + 1, sbc.Step());
        sbc.Write(HopperSbcV3.BankRegister, HopperSbcV3.NormalBank);
        sbc.Cpu.PC = 0x0200;
        Assert.Equal(4, sbc.Step());
    }

    private static void WriteFlash(HopperSbcV3 sbc, int address, byte value)
    {
        sbc.Write(HopperSbcV3.BankRegister, (byte)(HopperSbcV3.FlashBank | address / HopperSbcV3.PageSize));
        sbc.Write((ushort)(HopperSbcV3.WindowBase + address % HopperSbcV3.PageSize), value);
    }

    [Fact]
    public void TheResetButtonDoesNotResetTheUart()
    {
        var sbc = new HopperSbcV3();
        sbc.Reset();
        sbc.Write(0x00EF, 0x5A);                                     // the scratch register
        sbc.Reset();
        Assert.Equal(0x5A, sbc.Read(0x00EF));                        // MR is tied low
        sbc.PowerCycle();
        Assert.Equal(0, sbc.Read(0x00EF));
    }

    private sealed class Latch : IExpansionDevice
    {
        public readonly byte[] Registers = new byte[8];
        public byte Read(int register) => Registers[register];
        public byte Peek(int register) => Registers[register];
        public void Write(int register, byte value) => Registers[register] = value;
    }

    [Fact]
    public void TheExpansionSelectReachesADeviceOnTheHeader()
    {
        var sbc = new HopperSbcV3();
        sbc.Reset();
        Assert.Equal(0xFF, sbc.Read(0x00E7));                        // an empty header floats high
        Assert.Equal(0xFF, sbc.Peek(0x00E7));
        sbc.Write(0x00E3, 5);                                        // lost
        var latch = new Latch();
        sbc.Expansion = latch;
        sbc.Write(0x00E3, 5);
        Assert.Equal(5, latch.Registers[3]);
        Assert.Equal(5, sbc.Read(0x00E3));
        Assert.Equal(5, sbc.Peek(0x00E3));
    }

    [Fact]
    public void FlashImagesSaveAndLoad()
    {
        string path = Path.Combine(Path.GetTempPath(), $"v3flash-{Guid.NewGuid():N}.bin");
        try
        {
            var sbc = new HopperSbcV3();
            sbc.Flash.Data[0x12345] = 0x42;
            sbc.SaveFlash(path);
            Assert.Equal(Sst39Flash.Size, new FileInfo(path).Length);
            var other = new HopperSbcV3();
            other.LoadFlash(path);
            Assert.Equal(0x42, other.Flash.Data[0x12345]);
            Assert.Equal(0, other.Flash.Changes);
        }
        finally
        {
            File.Delete(path);
        }
    }

    [Fact]
    public void UartPrintsThroughTheBoard()
    {
        byte[] code =
        {
            0xA9, 0x80, 0x85, 0xEB, // E000 LCR = DLAB
            0xA9, 0x04, 0x85, 0xE8, // E004 DLL = 4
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
        Assert.InRange(sbc.Cycles, 2 * 694, 4 * 694);                // two characters at 115200 (8 MHz)
    }

    [Fact]
    public void UartAndViaShareTheIrqLine()
    {
        byte[] code =
        {
            0xA9, 0x80, 0x85, 0xEB, 0xA9, 0x04, 0x85, 0xE8, 0x64, 0xE9, 0xA9, 0x03, 0x85, 0xEB, // 115200 8N1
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
    public void PowerCycleClearsRamAndKeepsTheFlash()
    {
        var sbc = Boot(new byte[] { 0xDB });
        sbc.Write(0x1234, 0x99);
        sbc.Flash.Data[100] = 0x55;
        sbc.PowerCycle();
        Assert.Equal(0, sbc.Read(0x1234));
        Assert.Equal(0xDB, sbc.Read(0xE000));
        Assert.Equal(0x55, sbc.Flash.Data[100]);
    }

    [Fact]
    public void PokeWritesWhatTheDebuggerSees()
    {
        var sbc = Boot(new byte[] { 0xDB });
        sbc.Poke(0xE100, 0x12);
        Assert.Equal(0x12, sbc.Flash.Data[0xE100]);
        sbc.Poke(0x0300, 0x34);
        Assert.Equal(0x34, sbc.Peek(0x0300));
    }
}
