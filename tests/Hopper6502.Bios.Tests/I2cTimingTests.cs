using Xunit.Abstractions;

namespace Hopper6502.Bios.Tests;

/// <summary>
/// Checks the bit-banged I2C against the 24AA512's timing limits at 8 MHz (1 cycle = 125 ns).
/// The board runs one instruction at a time and every change of the lines the CPU drives (DDRB
/// bits 0 and 1) is stamped with the cycle count after that instruction: on the 65C02 every
/// store and read-modify-write writes in its last cycle, so that is when the line changes.
/// Covers the reset probe, reads (DIR, loading SYSTEST.COM) and writes (SYSTEST FILL).
/// </summary>
public class I2cTimingTests
{
    private readonly ITestOutputHelper log;

    public I2cTimingTests(ITestOutputHelper log) { this.log = log; }

    private const double NsPerCycle = 125.0;

    // the 24AA512's limits (Vcc 4.5-5.5 V, 400 kHz), in cycles at 8 MHz, rounded up
    private const int HighMin = 5;      // tHIGH    >= 600 ns
    private const int LowMin = 11;      // tLOW     >= 1300 ns
    private const int StartSetupMin = 5;  // tSU;STA >= 600 ns
    private const int StartHoldMin = 5;   // tHD;STA >= 600 ns
    private const int StopSetupMin = 5;   // tSU;STO >= 600 ns
    private const int DataSetupMin = 1;   // tSU;DAT >= 100 ns
    private const int BusFreeMin = 11;    // tBUF    >= 1300 ns

    private sealed class Meter
    {
        public long High = long.MaxValue, Low = long.MaxValue, StartSetup = long.MaxValue, StartHold = long.MaxValue,
            StopSetup = long.MaxValue, DataSetup = long.MaxValue, BusFree = long.MaxValue;
        public int Starts, Stops, Clocks;

        private bool scl = true, sda = true;     // released = high
        private long sclRose, sclFell = -1, sdaChanged = -1, startAt, stopAt = -1;
        private bool sdaChangedWhileLow;

        public void Edge(long now, bool newScl, bool newSda)
        {
            if (newScl != scl)
            {
                if (newScl)
                {
                    if (sclFell >= 0) Low = Math.Min(Low, now - sclFell);
                    if (sdaChangedWhileLow) DataSetup = Math.Min(DataSetup, now - sdaChanged);
                    sdaChangedWhileLow = false;
                    sclRose = now;
                    Clocks++;
                }
                else
                {
                    High = Math.Min(High, now - sclRose);
                    if (startAt > 0 && !sda) { StartHold = Math.Min(StartHold, now - startAt); startAt = 0; }
                    sclFell = now;
                }
                scl = newScl;
            }
            if (newSda != sda)
            {
                if (scl)
                {
                    if (!newSda)    // start
                    {
                        StartSetup = Math.Min(StartSetup, now - sclRose);
                        if (stopAt >= 0) BusFree = Math.Min(BusFree, now - stopAt);
                        startAt = now;
                        Starts++;
                    }
                    else            // stop
                    {
                        StopSetup = Math.Min(StopSetup, now - sclRose);
                        stopAt = now;
                        Stops++;
                    }
                }
                else
                {
                    sdaChanged = now;
                    sdaChangedWhileLow = true;
                }
                sda = newSda;
            }
        }
    }

    // runs instruction by instruction until the output since the mark contains the text
    private static void StepUntil(BiosMachine m, Meter meter, string text, long maxCycles)
    {
        long end = m.Cycles + maxCycles;
        int from = m.Output.Length;
        byte lines = (byte)(m.Sbc.Via.B.DrivenLow & 0x03);
        long checkAt = 0;
        while (true)
        {
            m.Sbc.Step();
            byte now = (byte)(m.Sbc.Via.B.DrivenLow & 0x03);
            if (now != lines)
            {
                meter.Edge(m.Cycles, (now & 0x01) == 0, (now & 0x02) == 0);
                lines = now;
            }
            if (m.Cycles >= checkAt)
            {
                checkAt = m.Cycles + 10_000;
                if (m.Output.IndexOf(text, from, StringComparison.Ordinal) >= 0) return;
                if (m.Cycles >= end) throw new TimeoutException($"'{text}' did not appear:\n{m.Output[from..]}");
            }
        }
    }

    private static void Command(BiosMachine m, Meter meter, string line, long maxCycles)
    {
        m.Type(line + "\r");
        StepUntil(m, meter, line + "\n", maxCycles);
        StepUntil(m, meter, "> ", maxCycles);
    }

    [Fact]
    public void I2cTimingMeetsTheEepromLimits()
    {
        var m = new BiosMachine(boot: false);
        m.Disk.Write("SYSTEST.COM", Builds.Applet("SysCallTest/SysTest.asm").Image, true);
        var meter = new Meter();
        m.Sbc.Reset();
        StepUntil(m, meter, "> ", 100_000_000);
        Command(m, meter, "DIR", 100_000_000);
        Command(m, meter, "SYSTEST FILL W.DAT 2", 500_000_000);
        Command(m, meter, "DIR", 100_000_000);

        void Show(string what, long cycles, int limitNs) =>
            log.WriteLine($"{what,-10} {cycles,4} cycles {cycles * NsPerCycle,7:F0} ns  (limit {limitNs} ns, margin {cycles * NsPerCycle - limitNs:F0} ns)");
        log.WriteLine($"{meter.Clocks} clocks, {meter.Starts} starts, {meter.Stops} stops");
        Show("tHIGH", meter.High, 600);
        Show("tLOW", meter.Low, 1300);
        Show("tSU;STA", meter.StartSetup, 600);
        Show("tHD;STA", meter.StartHold, 600);
        Show("tSU;STO", meter.StopSetup, 600);
        Show("tSU;DAT", meter.DataSetup, 100);
        Show("tBUF", meter.BusFree, 1300);

        Assert.True(meter.Clocks > 10_000);
        Assert.True(meter.High >= HighMin, $"tHIGH {meter.High} cycles");
        Assert.True(meter.Low >= LowMin, $"tLOW {meter.Low} cycles");
        Assert.True(meter.StartSetup >= StartSetupMin, $"tSU;STA {meter.StartSetup} cycles");
        Assert.True(meter.StartHold >= StartHoldMin, $"tHD;STA {meter.StartHold} cycles");
        Assert.True(meter.StopSetup >= StopSetupMin, $"tSU;STO {meter.StopSetup} cycles");
        Assert.True(meter.DataSetup >= DataSetupMin, $"tSU;DAT {meter.DataSetup} cycles");
        Assert.True(meter.BusFree >= BusFreeMin, $"tBUF {meter.BusFree} cycles");
    }
}
