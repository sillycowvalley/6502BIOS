unit Memory
{
    // The machine's memory and the heap, through the VM's instructions and services.

    uint Available { get system; }
    byte ReadByte(uint address) system;
    WriteByte(uint address, byte value) system;
    uint ReadWord(uint address) system;
    WriteWord(uint address, uint value) system;
}
