unit Colour
{
    // Hopper's colours (Reggie-16's Hopper_Library.md s.3.24), as TTLSim's library has them:
    // each a uint 0xRGB, 4 bits of red, green and blue. Screen shows each on the serial console
    // as the nearest of the eight ANSI colours (bright when any part is past half). Invert and
    // Selected are flags, not colours. Screen's default colours are the terminal's own, 0x1000,
    // which no colour here is.

    // Shades of Gray
    const uint Black        = 0x000;
    const uint DarkGray     = 0x666;
    const uint Gray         = 0x888;
    const uint LessGray     = 0xBBB;
    const uint LightGray    = 0xCCC;
    const uint LightestGray = 0xEEE;
    const uint White        = 0xFFF;
    const uint Invert       = 0xF000;

    // Boring generic colours
    const uint DarkBlue    = 0x003;
    const uint DarkGreen   = 0x030;
    const uint DarkCyan    = 0x033;
    const uint DarkRed     = 0x300;
    const uint DarkMagenta = 0x303;
    const uint DarkYellow  = 0x330;
    const uint Blue        = 0x00F;
    const uint Green       = 0x0F0;
    const uint Cyan        = 0x0FF;
    const uint Red         = 0xF00;
    const uint Magenta     = 0xF0F;
    const uint Yellow      = 0xFF0;
    const uint Purple      = 0x808;
    const uint Violet      = 0x90D;
    const uint Orange      = 0xF80;
    const uint Indigo      = 0x508;
    const uint Raspberry   = 0xF08;
    const uint Turquoise   = 0x0F8;
    const uint Ocean       = 0x08F;
    const uint Spring      = 0xF80;

    const uint Viridian    = 0x497; // Darker green
    const uint Avocado     = 0x9B4; // Olive green
    const uint JuneBud     = 0xDE5; // Brighter green

    const uint Denim       = 0x269; // Darker blue
    const uint DustyTeal   = 0x3A8;
    const uint HippieBlue  = 0x4AB; // Pale blue

    // Console Colors (assuming a black background, Screen.Print(..) defaults)
    const uint MatrixGreen         = 0x7F7;
    const uint MatrixBlue          = 0x88F;
    const uint MatrixOrange        = 0xF80;
    const uint MatrixCyan          = 0x0AE;
    const uint MatrixRed           = 0xF77;

    // ProgressTick colours when in console mode
    const uint ProgressTick        = 0x258;
    const uint ProgressBackground  = 0x68A;
    const uint ProgressText        = 0x006;
    const uint ProgressFace        = 0xDCB;
    const uint ProgressHighlight   = 0x3A8;

    // UI colours (Editor and Debugger)
    const uint MenuBlue            = Denim; // title bar background in editor
    const uint MenuGreen           = Viridian; // title bar background in debugger
    const uint MenuTextBlue        = HippieBlue; // menu text colour in editor
    const uint MenuTextGreen       = 0x242; // menu text colour in debugger

    const uint TitlePath    = 0x9F6; // path colour in the title bar
    const uint ModifiedPath = 0xF99; // path colour in the title bar if the file has been modified
    const uint AltKey       = 0x066;

    const uint ButtonFace   = 0xDCB;
    const uint ButtonText   = 0x006;
    const uint PopupText    = 0xFFF; // popup title text (and bar menu shortcut key)
    const uint PopupFace    = 0xCCD; // popup background
    const uint LabelText    = 0x000; // popup field label text
    const uint EditText     = 0x000; // popup edit field text
    const uint EditFace     = 0xEEE; // popup edit field background

    const uint StatusFace   = 0xDCB;
    const uint StatusText   = 0x006;
    const uint MarginText   = 0x006; // line numbers in left margin
    const uint MarginFace   = 0xAAA; // left margin for line numbers

    // Debugger:
    const uint ActiveRed      = 0xECC; // background for lines with breakpoints
    const uint ActiveGray     = 0xCCC; // background for current line
    const uint ListGray       = 0xDDD; // stack list background
    const uint ActiveListGray = 0xCCC; // current selected item in stack or variable list

    // Highlighter: used for syntax highlighting
    const uint Comment     = 0x0360;
    const uint Statement   = 0x060C;
    const uint Type        = 0x033F;
    const uint Delimiter   = 0x0636;
    const uint Constant    = 0x0900;
    const uint Private     = 0x0330;
    const uint Identifier  = 0x0000; // a lower-case name in he and hd
    const uint Public      = 0x0036;
    const uint Directive   = 0x0666;
    const uint Selected    = 0x8000; // high bit set

    const uint Instruction = 0x0C23;
    const uint Register    = 0x02C3;
    const uint Condition   = 0x023C;
}
