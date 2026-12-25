program edit
{

    #define UNIVERSAL
    #define SMALLCODE       // packed: Docs/Assembler.md, Small code
    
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
    uses "./Editor"
    Hopper()
    {
        Edit.Main();
    }
}
