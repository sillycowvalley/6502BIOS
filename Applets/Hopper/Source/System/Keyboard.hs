unit Keyboard
{
    // The terminal's keys (Reggie-16's Hopper_Library.md s.3.25), from the serial console: each
    // byte a key, and the VT100 sequences of the arrows and the like (ESC [ A ... ESC [ D,
    // ESC [ H, ESC [ F, ESC [ n ~) the keys they stand for. IsAvailable never waits; ReadKey
    // waits for a key. A serial terminal sends no releases: with Releases on, each key comes
    // twice, pressed and then released (the key with Release), so a program that waits for the
    // release sees a tap, and a key held down repeats as the terminal repeats it. There is no
    // pointer: ClickX ... ScrollDelta are 0.
    uses "/Source/System/IO"
    uses "/Source/System/Time"

    flags Key
    {
        NoKey = 0x0000, Alt = 0x0100, Control = 0x0200, Shift = 0x0400,
        Mask = 0xF0FF, Click = 0xE0FF, Scroll = 0xE0FE, ClickRight = 0xE0FD,
        Move = 0xE0FC, Release = 0x0800,
        Space = 0x0020, Delete = 0xE071, Backspace = 0x0008, Tab = 0xE00D,
        Enter = 0x000D, Escape = 0x001B, Period = 0x002E, ModSpace = 0xE029,
        ModEscape = 0xE076, ModEsc = 0xE076, ModInsert = 0xE070,
        ModBackspace = 0xE066, ModEnter = 0xE05A, ModPeriod = 0xE049,
        F1 = 0xE005, F2 = 0xE006, F3 = 0xE004, F4 = 0xE00C, F5 = 0xE003,
        F6 = 0xE00B, F7 = 0xE083, F8 = 0xE00A, F9 = 0xE001, F10 = 0xE009,
        F11 = 0xE078, F12 = 0xE007, Left = 0xE06B, Right = 0xE074,
        Up = 0xE075, Down = 0xE072, Home = 0xE06C, End = 0xE069,
        PageDown = 0xE07A, PageUp = 0xE07D, Mod0 = 0xE045, Mod1 = 0xE016,
        Mod2 = 0xE01E, Mod3 = 0xE026, Mod4 = 0xE025, Mod5 = 0xE02E,
        Mod6 = 0xE036, Mod7 = 0xE03D, Mod8 = 0xE03E, Mod9 = 0xE046,
        ModA = 0xE01C, ModB = 0xE032, ModC = 0xE021, ModD = 0xE023,
        ModE = 0xE024, ModF = 0xE02B, ModG = 0xE034, ModH = 0xE033,
        ModI = 0xE043, ModJ = 0xE03B, ModK = 0xE042, ModL = 0xE04B,
        ModM = 0xE03A, ModN = 0xE031, ModO = 0xE044, ModP = 0xE04D,
        ModQ = 0xE015, ModR = 0xE02D, ModS = 0xE01B, ModT = 0xE02C,
        ModU = 0xE03C, ModV = 0xE02A, ModW = 0xE01D, ModX = 0xE022,
        ModY = 0xE035, ModZ = 0xE01A, ControlA = 0xE21C, ControlC = 0xE221,
        ControlV = 0xE22A, A = 0x0041, B = 0x0042, C = 0x0043, D = 0x0044,
        E = 0x0045, F = 0x0046, G = 0x0047, H = 0x0048, I = 0x0049,
        J = 0x004A, K = 0x004B, L = 0x004C, M = 0x004D, N = 0x004E,
        O = 0x004F, P = 0x0050, Q = 0x0051, R = 0x0052, S = 0x0053,
        T = 0x0054, U = 0x0055, V = 0x0056, W = 0x0057, X = 0x0058,
        Y = 0x0059, Z = 0x005A, a = 0x0061, b = 0x0062, c = 0x0063,
        d = 0x0064, e = 0x0065, f = 0x0066, g = 0x0067, h = 0x0068,
        i = 0x0069, j = 0x006A, k = 0x006B, l = 0x006C, m = 0x006D,
        n = 0x006E, o = 0x006F, p = 0x0070, q = 0x0071, r = 0x0072,
        s = 0x0073, t = 0x0074, u = 0x0075, v = 0x0076, w = 0x0077,
        x = 0x0078, y = 0x0079, z = 0x007A, N0 = 0x0030, N1 = 0x0031,
        N2 = 0x0032, N3 = 0x0033, N4 = 0x0034, N5 = 0x0035, N6 = 0x0036,
        N7 = 0x0037, N8 = 0x0038, N9 = 0x0039
    }

    uint ClickX      { get { return 0; } }
    uint ClickY      { get { return 0; } }
    bool ClickUp     { get { return false; } }
    bool ClickDouble { get { return false; } }
    int  ScrollDelta { get { return 0; } }

    bool releases;
    Key  pending;          // a release to answer next (NoKey: none)

    // Key releases asked for: each key then comes again with Release
    bool Releases { get { return releases; } set { releases = value; pending = Key.NoKey; } }

    bool IsAvailable { get { return (pending != Key.NoKey) || IO.IsAvailable; } }

    // the next byte of a sequence, or 0 when none comes within about 20 ms
    char next()
    {
        long start = Time.Millis;
        while (!IO.IsAvailable)
        {
            if (Time.Millis - start > 20) { return char(0); }
        }
        return IO.Read();
    }

    // after ESC [: the key the sequence stands for
    Key sequence()
    {
        char c = next();
        switch (c)
        {
            case 'A': { return Key.Up; }
            case 'B': { return Key.Down; }
            case 'C': { return Key.Right; }
            case 'D': { return Key.Left; }
            case 'H': { return Key.Home; }
            case 'F': { return Key.End; }
        }
        if (!c.IsDigit()) { return Key.Escape; }
        uint n = byte(c) - 48;
        loop
        {
            c = next();
            if (!c.IsDigit()) { break; }
            n = n * 10 + (byte(c) - 48);
        }
        if (c != '~') { return Key.Escape; }
        switch (n)
        {
            case 1: { return Key.Home; }
            case 2: { return Key.ModInsert; }
            case 3: { return Key.Delete; }
            case 4: { return Key.End; }
            case 5: { return Key.PageUp; }
            case 6: { return Key.PageDown; }
            case 11: { return Key.F1; }
            case 12: { return Key.F2; }
            case 13: { return Key.F3; }
            case 14: { return Key.F4; }
            case 15: { return Key.F5; }
            case 17: { return Key.F6; }
            case 18: { return Key.F7; }
            case 19: { return Key.F8; }
            case 20: { return Key.F9; }
            case 21: { return Key.F10; }
            case 23: { return Key.F11; }
            case 24: { return Key.F12; }
        }
        return Key.Escape;
    }

    Key readByte()
    {
        char c = IO.Read();
        uint b = byte(c);
        if (b == 27)
        {
            char d = next();
            if (d == '[') { return sequence(); }
            if (d == 'O')
            {
                // ESC O P ... ESC O S: F1 to F4
                char f = next();
                switch (f)
                {
                    case 'P': { return Key.F1; }
                    case 'Q': { return Key.F2; }
                    case 'R': { return Key.F3; }
                    case 'S': { return Key.F4; }
                }
            }
            return Key.Escape;
        }
        if ((b == 127) || (b == 8)) { return Key.Backspace; }
        if (b == 10) { return Key.Enter; }
        if (b == 9) { return Key.Tab; }
        switch (b)
        {
            case 1:  { return Key.ControlA; }      // the Reggie keys that are Control and a letter
            case 3:  { return Key.ControlC; }
            case 22: { return Key.ControlV; }
        }
        return Key(b);
    }

    Key ReadKey()
    {
        if (pending != Key.NoKey)
        {
            Key released = pending;
            pending = Key.NoKey;
            return released;
        }
        Key k = readByte();
        if (releases) { pending = Key(uint(k) | uint(Key.Release)); }
        return k;
    }

    char ToChar(Key this)
    {
        uint k = uint(this);
        return ((k >= 32) && (k <= 127)) ? char(k) : char(0);
    }
}
