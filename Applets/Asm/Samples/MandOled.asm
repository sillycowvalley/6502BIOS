program MandOled
{
    // The Mandelbrot set in IEEE floats on a 128 x 64 OLED, in Hopper Assembly: the same picture
    // as Applets/C/Samples/fmandel.c. Each point is iterated z = z * z + c up to 24 times with
    // System/Float.asm; a point that never escapes is drawn with the C runtime's COled unit.
    // It fills in 8 rows at a time and prints the time; any key stops it.
    //
    // Build it on the board, where Install /usr put the units it uses:
    //     cd /usr/src/asm
    //     asm mandoled.asm
    //     mandoled
    // (The IDE's assembler does not look in /usr/include.)

    #define CPU_65C02S

    uses "/usr/include/c/czp"
    uses "/usr/include/system/float"
    uses "/usr/include/c/coled"
    uses "/usr/include/c/cprint"
    uses "/usr/include/c/cio"

    // the floats, 4 bytes each in zero page (low byte first)
    const byte cx    = 0x70;
    const byte cy    = 0x74;
    const byte zx    = 0x78;
    const byte zy    = 0x7C;
    const byte xx    = 0x80;
    const byte yy    = 0x84;
    const byte start = 0x88;            // millis() at the start (a long)
    const byte px    = 0x8C;
    const byte py    = 0x8D;
    const byte n     = 0x8E;

    const byte maxIter = 24;

    // IEEE single constants, low byte first
    const byte[] stepX  = { 0x00, 0x00, 0xC0, 0x3C };     // 0.0234375: 3 / 128
    const byte[] stepY  = { 0x00, 0x00, 0x20, 0x3D };     // 0.0390625: 2.5 / 64
    const byte[] leftX  = { 0x66, 0x66, 0x06, 0xC0 };     // -2.1
    const byte[] topY   = { 0x00, 0x00, 0xA0, 0xBF };     // -1.25
    const byte[] two    = { 0x00, 0x00, 0x00, 0x40 };     // 2.0
    const byte[] four   = { 0x00, 0x00, 0x80, 0x40 };     // 4.0

    const string noOled  = "No OLED on the I2C header\n";
    const string stopped = "Stopped\n";
    const string ms      = " ms\n";

    // NEXT = the float at zero page X
    loadNext()
    {
        LDA 0x00, X
        STA ZP.NEXT0
        LDA 0x01, X
        STA ZP.NEXT1
        LDA 0x02, X
        STA ZP.NEXT2
        LDA 0x03, X
        STA ZP.NEXT3
    }

    // TOP = the float at zero page X
    loadTop()
    {
        LDA 0x00, X
        STA ZP.TOP0
        LDA 0x01, X
        STA ZP.TOP1
        LDA 0x02, X
        STA ZP.TOP2
        LDA 0x03, X
        STA ZP.TOP3
    }

    // the float at zero page X = NEXT
    storeNext()
    {
        LDA ZP.NEXT0
        STA 0x00, X
        LDA ZP.NEXT1
        STA 0x01, X
        LDA ZP.NEXT2
        STA 0x02, X
        LDA ZP.NEXT3
        STA 0x03, X
    }

    // TOP = the constant at A (low), Y (high)
    loadConst()
    {
        STA ZP.IDXL
        STY ZP.IDXH
        LDY #3
        loop
        {
            LDA [ZP.IDX], Y
            STA ZP.TOP0, Y
            DEY
            if (MI) { break; }
        }
    }

    // n = the iterations for c = (cx, cy) before |z| > 2, at most maxIter
    iterate()
    {
        LDX #7
        loop
        {
            STZ zx, X                   // zx = zy = 0
            DEX
            if (MI) { break; }
        }
        STZ n
        loop
        {
            LDX #zx                     // xx = zx * zx
            loadNext();
            LDX #zx
            loadTop();
            Float.Mul();
            LDX #xx
            storeNext();
            LDX #zy                     // yy = zy * zy
            loadNext();
            LDX #zy
            loadTop();
            Float.Mul();
            LDX #yy
            storeNext();
            LDX #xx                     // xx + yy > 4: out
            loadTop();
            Float.Add();
            LDA #(four % 256)
            LDY #(four / 256)
            loadConst();
            Float.GT();
            if (C) { break; }
            LDX #zx                     // zy = 2 * zx * zy + cy
            loadNext();
            LDX #zy
            loadTop();
            Float.Mul();
            LDA #(two % 256)
            LDY #(two / 256)
            loadConst();
            Float.Mul();
            LDX #cy
            loadTop();
            Float.Add();
            LDX #zy
            storeNext();
            LDX #xx                     // zx = xx - yy + cx
            loadNext();
            LDX #yy
            loadTop();
            Float.Sub();
            LDX #cx
            loadTop();
            Float.Add();
            LDX #zx
            storeNext();
            INC n
            LDA n
            CMP #maxIter
            if (Z) { break; }
        }
    }

    // A row: every point of cy's row, drawn if it stays in
    row()
    {
        LDA #(leftX % 256)              // cx = -2.1
        LDY #(leftX / 256)
        loadConst();
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA cx, X
            DEX
            if (MI) { break; }
        }
        STZ px
        loop
        {
            iterate();
            LDA n
            CMP #maxIter
            if (Z)
            {
                LDA px
                STA ZP.M0
                STZ ZP.M1
                LDA py
                STA ZP.M2
                STZ ZP.M3
                LDA #1
                STA ZP.M8
                COled.Pixel();
            }
            LDX #cx                     // cx += stepX
            loadNext();
            LDA #(stepX % 256)
            LDY #(stepX / 256)
            loadConst();
            Float.Add();
            LDX #cx
            storeNext();
            INC px
            LDA px
            CMP #128
            if (Z) { break; }
        }
    }

    Hopper()
    {
        COled.Begin();
        LDA ZP.TOP0
        if (Z)
        {
            LDA #(noOled % 256)
            LDY #(noOled / 256)
            CPrint.Text();
            return;
        }
        COled.Clear();
        COled.Show();
        CIo.Millis();
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA start, X
            DEX
            if (MI) { break; }
        }
        LDA #(topY % 256)               // cy = -1.25
        LDY #(topY / 256)
        loadConst();
        LDX #3
        loop
        {
            LDA ZP.TOP0, X
            STA cy, X
            DEX
            if (MI) { break; }
        }
        STZ py
        loop
        {
            row();
            LDX #cy                     // cy += stepY
            loadNext();
            LDA #(stepY % 256)
            LDY #(stepY / 256)
            loadConst();
            Float.Add();
            LDX #cy
            storeNext();
            LDA py
            AND #7
            CMP #7
            if (Z)
            {
                COled.Show();
                CIo.KbHit();
                LDA ZP.TOP0
                if (NZ)
                {
                    CIo.GetCh();
                    LDA #(stopped % 256)
                    LDY #(stopped / 256)
                    CPrint.Text();
                    return;
                }
            }
            INC py
            LDA py
            CMP #64
            if (Z) { break; }
        }
        // the time: millis() - start
        CIo.Millis();
        SEC                             // (no loop: CPX would change the borrow)
        LDA ZP.TOP0
        SBC start
        STA ZP.TOP0
        LDA ZP.TOP1
        SBC start + 1
        STA ZP.TOP1
        LDA ZP.TOP2
        SBC start + 2
        STA ZP.TOP2
        LDA ZP.TOP3
        SBC start + 3
        STA ZP.TOP3
        CPrint.PrintLong();
        LDA #(ms % 256)
        LDY #(ms / 256)
        CPrint.Text();
    }
}
