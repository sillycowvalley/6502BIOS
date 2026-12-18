program VMD
{
    // vmd: vm for a VM program too big for memory (Docs/Man/man1/vmd.1): its functions are read
    // from its file when they are called, into a cache of pages. vm hands such a program to it.
    #define DEMAND
    #define UNIVERSAL
    
#ifdef UNIVERSAL        
    #define CPU_65C02
#else
    #define CPU_65C02S    
#endif

    //#define DEBUG
    
    uses "../System/Definitions"
    uses "../System/Args"
    uses "../System/Shared"
    uses "../System/Print"
    uses "../System/Long"
    uses "../System/File"
    uses "../System/Memory"
    uses "../System/Char"
    uses "../System/Serial"
    uses "../System/GPIO"
    
    uses "Runtime"
    
    uses "Loader"

    Hopper()
    {
        Loader.Run();
    }
}
