using System.Runtime.InteropServices.JavaScript;
using Hopper6502.Emu;

namespace Hopper6502;

/// <summary>
/// The sound card on the visitor's speakers, through the browser's audio (wwwroot/sound.js), as
/// TTLSim's web page plays it: each tick makes the samples of the cycles the board has just run and queues
/// them. Nothing is sent while there is nothing to hear.
/// </summary>
public sealed partial class WebSoundOutput : ISoundOutput
{
    [JSImport("play", "sound")] private static partial void Play([JSMarshalAs<JSType.MemoryView>] Span<byte> pcm, int rate);

    private static bool loaded;

    private readonly SoundStream stream;
    private long lastCycles;
    private double owed;

    public WebSoundOutput(SoundStream stream)
    {
        this.stream = stream;
        lastCycles = stream.BoardCycles;
        Problem = loaded ? null : "Sound is off: this browser did not load the page's sound script.";
    }

    public static async Task LoadAsync()
    {
        try
        {
            await JSHost.ImportAsync("sound", "../sound.js");
            loaded = true;
        }
        catch (JSException)
        {
            loaded = false;
        }
    }

    public string? Problem { get; }

    public void Pump()
    {
        long cycles = stream.BoardCycles;
        long hz = stream.ClockHz;
        if (Problem != null || hz <= 0 || !stream.Audible)
        {
            stream.Skip();
            lastCycles = cycles;
            owed = 0;
            return;
        }
        owed += (cycles - lastCycles) * (double)stream.SampleRate / hz;
        lastCycles = cycles;
        int most = stream.SampleRate / 10;             // a tick later than this (a hidden tab) drops the rest
        int count = (int)Math.Min(owed, most);
        if (count == 0) return;
        owed = owed > most ? 0 : owed - count;
        var stereo = new float[count * 2];
        stream.Render(stereo);
        if (!stereo.AsSpan().ContainsAnyExcept(0f)) return;
        var pcm = new byte[stereo.Length * 2];
        for (int i = 0; i < stereo.Length; i++)
        {
            short sample = (short)(stereo[i] * 32767f);
            pcm[2 * i] = (byte)sample;
            pcm[2 * i + 1] = (byte)(sample >> 8);
        }
        Play(pcm, stream.SampleRate);
    }

    public void Dispose() { }
}
