program He
{
    // he: the Hopper editor (Docs/HopperEditor.md, Docs/Man/man1/he.1). edit's code (Editor.asm
    // and its units) built with HOPPER_EDIT: Hopper source in colour, and the mouse (xterm's
    // reporting, SGR) places the cursor, scrolls and marks the block. edit itself is unchanged.

    #define HOPPER_EDIT
    #define UNIVERSAL
    
#ifdef UNIVERSAL        
    #define CPU_65C02
#else
    #define CPU_65C02S    
#endif

    //#define DEBUG
    
    //#define TURBO
    
    uses "../System/Definitions"
    uses "../System/Print"
    uses "../System/Screen"
    uses "../System/Memory"
    uses "../System/File"
    uses "../System/Serial"
    uses "../System/Time"
    uses "../System/Debug"
    uses "../System/ScreenBuffer"
    uses "../System/Char"
    uses "../System/Args"
    uses "../System/Long"
    uses "../System/Shared"
     
    uses "./Keyboard"
    uses "./GapBuffer"
    uses "./View"
    uses "./Help"
    uses "./Prompt"
    uses "./Highlight"
    uses "./Editor"
    
    Hopper()
    {
        Edit.Main();
    }
}
