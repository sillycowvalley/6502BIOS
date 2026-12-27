unit Pins
{
    // The Reggie-16 GPIO card in a slot of the v3 board: sixteen lines, all at once, each an input or
    // an output (Boards/HopperSBCv3/HopperSBCv3.md; TTLSim's GPIO_Module.md). A word is A = lines 0 to 7,
    // X = lines 8 to 15. Every line is an input after a reset, and one with nothing on it reads 0.
    //
    // One line at a time is the BIOS's: line n is pin 16 + n of PinMode, PinRead and PinWrite
    // (GPIO.asm). The BIOS writes the card from its copies of the two words, so Write and Mode keep
    // those (Address.CardPins) too. The window is addressed absolutely only, and no interrupt may
    // come between a word's bytes.

    const uint High      = 0xE008;      // the high byte every card shares
    const uint Direction = 0xE009;
    const uint Data      = 0xE00D;

    // Input: X:A = the outputs' levels. Lines that are inputs keep theirs for when they become outputs.
    // Preserves A, X and Y.
    Write()
    {
        PHP
        SEI
        STA Address.CardPins
        STX Address.CardPins+1
        STX High
        STA Data
        PLP
    }

    // Input: X:A = the directions, a 1 for an output. Preserves A, X and Y.
    Mode()
    {
        PHP
        SEI
        STA Address.CardPins+2
        STX Address.CardPins+3
        STX High
        STA Direction
        PLP
    }

    // Output: X:A = the lines as they stand, outputs too. Preserves Y.
    Read()
    {
        PHP
        SEI
        LDA Data
        LDX High
        PLP
    }

    // Output: X:A = the card's direction word. Preserves Y.
    ReadMode()
    {
        PHP
        SEI
        LDA Direction
        LDX High
        PLP
    }
}
