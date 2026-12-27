using System.Runtime.InteropServices;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// The PC's speakers, as TTLSim's Ida plays them: a <see cref="SoundStream"/> played on the PC's default
/// output through Windows' own wave API (winmm), so the IDE needs no
/// audio package. Four buffers of 1,024 samples, 23 ms each, are kept queued
/// at the device; a thread of its own refills each one the device has
/// finished with. A PC with no output device leaves the IDE silent and says
/// so once (<see cref="Problem"/>).
/// </summary>
public sealed class WaveOutput : ISoundOutput
{
    private const int Frames = 1_024;
    private const int BufferCount = 4;

    private const int WaveMapper = -1;
    private const int CallbackNull = 0;
    private const int WhdrDone = 0x01;
    private const short WaveFormatPcm = 1;

    [StructLayout(LayoutKind.Sequential)]
    private struct WaveFormatEx
    {
        public short FormatTag;
        public short Channels;
        public int SamplesPerSec;
        public int AvgBytesPerSec;
        public short BlockAlign;
        public short BitsPerSample;
        public short Size;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct WaveHdr
    {
        public IntPtr Data;
        public int BufferLength;
        public int BytesRecorded;
        public IntPtr User;
        public int Flags;
        public int Loops;
        public IntPtr Next;
        public IntPtr Reserved;
    }

    [DllImport("winmm.dll")]
    private static extern int waveOutOpen(out IntPtr handle, int deviceId, ref WaveFormatEx format,
        IntPtr callback, IntPtr instance, int flags);

    [DllImport("winmm.dll")]
    private static extern int waveOutPrepareHeader(IntPtr handle, IntPtr header, int size);

    [DllImport("winmm.dll")]
    private static extern int waveOutUnprepareHeader(IntPtr handle, IntPtr header, int size);

    [DllImport("winmm.dll")]
    private static extern int waveOutWrite(IntPtr handle, IntPtr header, int size);

    [DllImport("winmm.dll")]
    private static extern int waveOutReset(IntPtr handle);

    [DllImport("winmm.dll")]
    private static extern int waveOutClose(IntPtr handle);

    private static readonly int HeaderSize = Marshal.SizeOf<WaveHdr>();
    private static readonly int FlagsOffset = (int)Marshal.OffsetOf<WaveHdr>(nameof(WaveHdr.Flags));

    private readonly SoundStream stream;
    private readonly IntPtr device;
    private readonly IntPtr[] headers = new IntPtr[BufferCount];
    private readonly IntPtr[] data = new IntPtr[BufferCount];
    private readonly Thread? thread;
    private volatile bool stopping;

    public WaveOutput(SoundStream stream)
    {
        this.stream = stream;
        var format = new WaveFormatEx
        {
            FormatTag = WaveFormatPcm,
            Channels = 2,
            SamplesPerSec = stream.SampleRate,
            BitsPerSample = 16,
            BlockAlign = 4,
            AvgBytesPerSec = stream.SampleRate * 4,
            Size = 0,
        };
        int result;
        try
        {
            result = waveOutOpen(out device, WaveMapper, ref format, IntPtr.Zero, IntPtr.Zero, CallbackNull);
        }
        catch (Exception e) when (e is DllNotFoundException or EntryPointNotFoundException)
        {
            Problem = "Sound is off: this PC has no Windows wave output.";
            return;
        }
        if (result != 0)
        {
            Problem = $"Sound is off: no output device would open (winmm error {result}).";
            device = IntPtr.Zero;
            return;
        }

        for (int i = 0; i < BufferCount; i++)
        {
            data[i] = Marshal.AllocHGlobal(Frames * 4);
            headers[i] = Marshal.AllocHGlobal(HeaderSize);
            var header = new WaveHdr { Data = data[i], BufferLength = Frames * 4 };
            Marshal.StructureToPtr(header, headers[i], false);
            waveOutPrepareHeader(device, headers[i], HeaderSize);
            Marshal.WriteInt32(headers[i], FlagsOffset, Marshal.ReadInt32(headers[i], FlagsOffset) | WhdrDone);
        }

        thread = new Thread(Run) { IsBackground = true, Name = "Hopper 6502 sound", Priority = ThreadPriority.AboveNormal };
        thread.Start();
    }

    /// <summary>Why there is no sound, or null when there is.</summary>
    public string? Problem { get; }

    /// <summary>The device's thread plays the stream; with no device, its writes are taken and not heard.</summary>
    public void Pump()
    {
        if (Problem != null) stream.Skip();
    }

    private void Run()
    {
        var samples = new float[Frames * 2];
        var pcm = new short[Frames * 2];
        while (!stopping)
        {
            bool wrote = false;
            for (int i = 0; i < BufferCount && !stopping; i++)
            {
                if ((Marshal.ReadInt32(headers[i], FlagsOffset) & WhdrDone) == 0) continue;
                stream.Render(samples);
                for (int k = 0; k < samples.Length; k++)
                {
                    pcm[k] = (short)(samples[k] * 30_000f);
                }
                Marshal.Copy(pcm, 0, data[i], pcm.Length);
                Marshal.WriteInt32(headers[i], FlagsOffset, Marshal.ReadInt32(headers[i], FlagsOffset) & ~WhdrDone);
                waveOutWrite(device, headers[i], HeaderSize);
                wrote = true;
            }
            if (!wrote) Thread.Sleep(5);
        }
    }

    public void Dispose()
    {
        if (device == IntPtr.Zero) return;
        stopping = true;
        thread?.Join(500);
        waveOutReset(device);
        for (int i = 0; i < BufferCount; i++)
        {
            waveOutUnprepareHeader(device, headers[i], HeaderSize);
            Marshal.FreeHGlobal(headers[i]);
            Marshal.FreeHGlobal(data[i]);
        }
        waveOutClose(device);
    }
}
