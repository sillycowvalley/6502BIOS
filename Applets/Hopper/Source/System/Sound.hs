unit Sound
{
    // Sound (Reggie-16's Hopper_Library.md s.3.26): the Reggie terminal's four channels. The board
    // has no sound: IsAvailable is false, Play takes the steps and plays none, Busy is 0.
    bool IsAvailable { get { return false; } }

    bool Play(byte channel, int[] steps, int priority) { return false; }
    Frame() { }
    Stop(byte channel) { }
    int Busy(byte channel) { return 0; }

    uint frameMs;        // 0 until set: 20
    uint FrameMs
    {
        get { return (frameMs == 0) ? 20 : frameMs; }
        set { frameMs = value; }
    }

    bool Tone(byte channel, uint frequency, uint ms) { return false; }
}
