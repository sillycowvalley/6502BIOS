program OledTest
{
    // COled (Applets/C/Runtime/COled.asm) as a cca program calls it: begins (and prints the
    // result), draws a pixel, a rectangle and text, and shows. OledUnitTests checks the picture.

    #define CPU_65C02S

    uses "../../../Applets/C/Runtime/COled"     // with CZP and CRuntime: no System units

    const string hi = "Hi";

    Hopper()
    {
        COled.Begin();
        LDA ZP.TOP0
        ORA ZP.TOP1
        CLC
        ADC #'0'
        printChar();
        LDA #0x0A
        printChar();

        LDA #64                         // the pixel at 64, 32
        STA ZP.M0
        STZ ZP.M1
        LDA #32
        STA ZP.M2
        STZ ZP.M3
        LDA #1
        STA ZP.M8
        COled.Pixel();

        LDA #0xFF                       // the pixel at -1, 5: not drawn
        STA ZP.M0
        STA ZP.M1
        LDA #5
        STA ZP.M2
        STZ ZP.M3
        COled.Pixel();

        STZ ZP.M0                       // a rectangle 128 x 2 at 0, 0
        STZ ZP.M1
        STZ ZP.M2
        STZ ZP.M3
        LDA #128
        STA ZP.M4
        STZ ZP.M5
        LDA #2
        STA ZP.M6
        STZ ZP.M7
        COled.Rect();

        LDA #10                         // cleared 4 x 2 at 10, 0
        STA ZP.M0
        STZ ZP.M1
        STZ ZP.M2
        STZ ZP.M3
        LDA #4
        STA ZP.M4
        STZ ZP.M8
        COled.Rect();

        LDA #10                         // "Hi" at 10, 20
        STA ZP.M0
        STZ ZP.M1
        LDA #20
        STA ZP.M2
        STZ ZP.M3
        LDA #(hi % 256)
        STA ZP.STRL
        LDA #(hi / 256)
        STA ZP.STRH
        COled.Text();

        LDA #100                        // 'z' at 100, 50
        STA ZP.M0
        STZ ZP.M1
        LDA #50
        STA ZP.M2
        STZ ZP.M3
        LDA #'z'
        COled.Char();

        COled.Show();
    }

    printChar()
    {
        LDX #0x24                       // PrintChar
        JMP [ZP.BIOSDISPATCH]
    }
}
