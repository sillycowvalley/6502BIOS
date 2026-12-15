unit Runtime
{
    // Programs: the BIOS runs one at a time, so Chain takes Execute's place.

    // A command line the shell runs after this program ends; a refusal faults 0x11
    Chain(string line) system;
}
