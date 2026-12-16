namespace Hopper6502;

/// <summary>
/// File → New Applet and New ROM Program: a small program that builds and runs as it is. UI-free.
/// </summary>
public static class Templates
{
    /// <summary>True for a name a program can have: a letter, then letters and digits (at most 30).</summary>
    public static bool IsValidName(string name) =>
        name.Length is >= 1 and <= 30 && char.IsAsciiLetter(name[0]) && name.All(char.IsAsciiLetterOrDigit);

    /// <summary>
    /// Writes Name.asm, a BIOS applet that prints a greeting, in a folder. The applet uses the
    /// System units: inside a copy of the repository's Applets folder it refers to them where
    /// they are; anywhere else they are copied next to it once (Applets/System and Interface,
    /// as the repository lays them out), from <paramref name="appletsSource"/>. Returns the
    /// program's path and the folders copied (none when there was nothing to copy).
    /// </summary>
    public static (string Path, List<string> Copied) CreateApplet(string folder, string name, string appletsSource)
    {
        if (!IsValidName(name)) throw new ArgumentException($"'{name}' is not a program name (a letter, then letters and digits).");
        string full = Path.GetFullPath(folder);
        HostFiles.Current.CreateFolder(full);
        string program = Path.Combine(full, name + ".asm");
        if (HostFiles.Current.FileExists(program)) throw new IOException($"{program} is there already.");

        var copied = new List<string>();
        string? system = FindSystemAbove(full);
        if (system == null)
        {
            string sourceApplets = Path.GetFullPath(appletsSource);
            string sourceInterface = Path.Combine(Path.GetDirectoryName(sourceApplets)!, "Interface");
            if (!HostFiles.Current.FolderExists(Path.Combine(sourceApplets, "System")) || !HostFiles.Current.FolderExists(sourceInterface))
                throw new DirectoryNotFoundException($"The System units were not found in {sourceApplets}.");
            system = Path.Combine(full, "Applets", "System");
            if (!HostFiles.Current.FolderExists(system))
            {
                CopyFolder(Path.Combine(sourceApplets, "System"), system);
                copied.Add(system);
            }
            string iface = Path.Combine(full, "Interface");
            if (!HostFiles.Current.FolderExists(iface))
            {
                CopyFolder(sourceInterface, iface);
                copied.Add(iface);
            }
        }
        string uses = Path.GetRelativePath(full, system).Replace('\\', '/');
        HostFiles.Current.WriteText(program, AppletSource(name, uses));
        return (program, copied);
    }

    /// <summary>Writes Name.asm, an 8K ROM program that prints a greeting through the serial port itself (no BIOS needed), on either board.</summary>
    public static string CreateRomProgram(string folder, string name)
    {
        if (!IsValidName(name)) throw new ArgumentException($"'{name}' is not a program name (a letter, then letters and digits).");
        string full = Path.GetFullPath(folder);
        HostFiles.Current.CreateFolder(full);
        string program = Path.Combine(full, name + ".asm");
        if (HostFiles.Current.FileExists(program)) throw new IOException($"{program} is there already.");
        HostFiles.Current.WriteText(program, RomSource(name));
        return program;
    }

    /// <summary>Writes Name.hs, a Hopper program that says hello, in the folder (made if need be); its path.</summary>
    public static string CreateHopperProgram(string folder, string name)
    {
        if (!IsValidName(name)) throw new ArgumentException($"'{name}' is not a program name (a letter, then letters and digits).");
        string full = Path.GetFullPath(folder);
        HostFiles.Current.CreateFolder(full);
        string program = Path.Combine(full, name + ".hs");
        if (HostFiles.Current.FileExists(program)) throw new IOException($"{program} is there already.");
        HostFiles.Current.WriteText(program, HopperSource(name));
        return program;
    }

    /// <summary>A new Hopper program's text.</summary>
    public static string HopperSource(string name) =>
        "program " + name + "\n{\n    uses \"/Source/System/System\"\n    uses \"/Source/System/IO\"\n\n" +
        "    Hopper()\n    {\n        IO.WriteLn(\"Hello, World!\");\n    }\n}\n";

    /// <summary>The System folder of an Applets folder at or above a folder, or null.</summary>
    private static string? FindSystemAbove(string folder)
    {
        for (var dir = new DirectoryInfo(folder); dir != null; dir = dir.Parent)
        {
            string system = Path.Combine(dir.FullName, "System");
            if (HostFiles.Current.FileExists(Path.Combine(system, "Definitions.asm")) && string.Equals(dir.Name, "Applets", StringComparison.OrdinalIgnoreCase))
                return system;
            string below = Path.Combine(dir.FullName, "Applets", "System");
            if (HostFiles.Current.FileExists(Path.Combine(below, "Definitions.asm")) && dir.FullName == folder) return below;
        }
        return null;
    }

    private static void CopyFolder(string from, string to)
    {
        HostFiles.Current.CreateFolder(to);
        foreach (string file in HostFiles.Current.Entries(from).Where(HostFiles.Current.FileExists).ToList())
            HostFiles.Current.WriteBytes(Path.Combine(to, Path.GetFileName(file)), HostFiles.Current.ReadBytes(file));
    }

    public static string AppletSource(string name, string systemFolder) => $$"""
        program {{name}}
        {
            // A BIOS applet: the BIOS loads it at 0x0B00 and calls Hopper(); returning goes
            // back to the BIOS prompt. F5 builds it, uploads it to the emulated BIOS and runs it.
            #define CPU_65C02

            uses "{{systemFolder}}/Definitions"
            uses "{{systemFolder}}/Print"
            uses "{{systemFolder}}/Serial"

            const string greeting = "Hello from {{name}}!\n";

            Hopper()
            {
                LDA #(greeting % 256)
                STA ZP.STRL
                LDA #(greeting / 256)
                STA ZP.STRH
                Print.String();
            }
        }

        """;

    public static string RomSource(string name) => $$"""
        program {{name}}
        {
            // A ROM program for the Hopper 6502 SBC, without the BIOS: it sets up the serial port
            // itself and prints a greeting. Debug -> Run Mode -> ROM program runs it (F5).
            // It builds for the board chosen in Debug -> Board: the 16550 UART on v2, the FT245R USB
            // FIFO on v3.
            #define CPU_65C02
            #define ROM_8K

        #ifdef USB_FT245
            const byte serialData   = 0xE8; // FT245R: transmit / receive
            const byte serialStatus = 0xE9; // bit 6 = room to send, bit 7 = a byte waiting
            const byte readyToSend  = 0x40;
        #else
            const byte serialData   = 0xE8; // 16550: transmit / receive (divisor latch low while LCR bit 7 is set)
            const byte uartDlm      = 0xE9; // divisor latch high (LCR bit 7 set)
            const byte uartFcr      = 0xEA;
            const byte uartLcr      = 0xEB;
            const byte uartMcr      = 0xEC;
            const byte serialStatus = 0xED; // line status: bit 5 = ready to send, bit 6 = all sent
            const byte readyToSend  = 0x20;
        #endif

            const string greeting = "Hello from {{name}}!\n";

            Hopper()
            {
        #ifdef USB_FT245
                // v3: the FIFO needs no set-up (USB sets the pace)
        #else
                LDA #0x80
                STA uartLcr                 // the divisor latch
                LDA #1
                STA serialData              // 115200 baud from the 1.8432 MHz crystal
                STZ uartDlm
                LDA #0x03
                STA uartLcr                 // 8 bits, no parity, 1 stop bit
                LDA #0x07
                STA uartFcr                 // FIFOs on
                LDA #0x22
                STA uartMcr                 // RTS on, automatic RTS/CTS
        #endif
                LDX #0
                loop
                {
                    LDA greeting, X
                    if (Z) { break; }
                    TAY
                    loop
                    {
                        LDA serialStatus
                        AND #readyToSend
                        if (NZ) { break; }  // ready to send
                    }
                    STY serialData
                    INX
                }
        #ifdef UART_16C550
                loop
                {
                    LDA serialStatus
                    AND #0x40
                    if (NZ) { break; }      // the last byte has left the UART's FIFO
                }
        #endif
                // falling off the end of Hopper() in a ROM program stops the CPU (STP)
            }
        }

        """;
}
