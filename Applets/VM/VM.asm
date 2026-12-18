program VM
{
    // vm: runs a VM program (Docs/Man/man1/vm.1). One too big for memory goes to vmd.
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
