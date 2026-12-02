# Decisions awaiting approval

Decisions made while the maintainer was away, to approve or reverse. Each says what was
decided, why, and how hard it is to undo. Once approved, the decision moves into CLAUDE.md
or the docs and leaves this list.

## Status at 11:50 UTC: all work merged, all sessions finished

- **ide-foundation** (all tests pass: 506): assembler (smaller output than Hopper's toolchain), emulator (passes Klaus Dormann's 6502 and 65C02 tests), the Avalonia IDE (editor, build, console, debugger, listing, profiler, Board Files, File → New Applet / New ROM Program, Help → Quick Reference (F1), applet upload, Copy File to Board, release/CI workflows).
- **Goal 1 met** (applet tests run on both the old and the new BIOS): every applet in Applets/ builds in the IDE and runs on the emulated board under the new BIOS (EDIT edits and saves; CC compiles and runs every C sample; VASM + VM run the VM samples; the C and VM tools work; dot and NRL run).
- **New BIOS** (`BIOS/`): 6.6 KB in an 8K ROM at 0xE000, plain 65C02, floats and C file calls included. The IDE uses it by default.
- **Speed, old BIOS vs new** (emulated cycles at 8 MHz, tests/Hopper6502.Integration.Tests/BenchmarkTests):

  | Work | Old BIOS | New BIOS | Change |
  |------|---------:|---------:|-------:|
  | Boot to prompt | 269,132 | 75,062 | −72% |
  | DIR | 487,136 | 219,137 | −55% |
  | MEM | 266,184 | 88,390 | −67% |
  | FORMAT | 430,456 | 406,040 | −6% (bound by the EEPROM's write cycle) |
  | VASM NOEL | 7,516,388 | 4,243,987 | −44% |
  | VM NOEL | 7,830,703 | 6,243,274 | −20% |
  | CC HELLO | 13,658,532 | 7,516,445 | −45% |
  | run HELLO | 805,602 | 269,027 | −67% |

  New BIOS: 6,802 bytes of the 8K ROM. Most applet time is now spent loading the applet from the EEPROM (CC is 92 sectors) and in the VM's already tight threaded interpreter; no applet-side change found worth more than 3%, so the applets' code is unchanged.

- **All child sessions are finished**; everything is on `ide-foundation`. Nothing was pushed to main.
- **For you in the morning**: read this file; decide O8 (merging to main publishes v0.1.0-alpha.1), O9 (licence), O13 (FASTCODE), the product name (A2), and approve or reverse the rest. Then try the IDE on Windows with the checklist in Docs/IDE.md ("Things to check on Windows"), and the I2C timing on the real board (O26). BIOS-side speed work has reached diminishing returns (saves are bound by the EEPROM's 5 ms page writes, loads by bit-banged I2C reads); next is applet-side speed. The emulator and assembler sessions are finished.

## Process

| # | Decision | Why | To undo |
|---|----------|-----|---------|
| P1 | All IDE work is integrated on branch `ide-foundation`. Child sessions work on their own branches (`ide-emulator`, `ide-app`, `bios-clean`, ...) and are merged into `ide-foundation` only after the parent session has fetched them and run `dotnet test`. Nothing goes to `main`. | Same rule as Wren: the maintainer reviews and merges into main. | Merge `ide-foundation` into main when happy (one pull request). |
| P2 | Work is split between child sessions so the maintainer's messages do not interrupt it (his suggestion). The parent checks on them regularly and merges. | Long tasks finish without interruption. | - |

## Architecture

| # | Decision | Why | To undo |
|---|----------|-----|---------|
| A1 | The app is Avalonia 11 + AvaloniaEdit in Wren's Windows 7 look, not WPF. | Following Wren (the maintainer's suggestion); also builds and tests headless on Linux, so the cloud sessions can check the UI with screenshots. | Hard once the app exists. |
| A2 | Project names: `Hopper6502` (app), `Hopper6502.Asm`, `Hopper6502.Emu`, one test project each plus `Hopper6502.Integration.Tests`. | Mirrors Wren's layout (Wren, Wren.Asm, Wren.Emu). A friendlier product name (a bird, like Wren?) is the maintainer's call. | Rename: easy now, harder later. |
| A3 | The assembler predefines the Hopper SBC board symbols CPU_8MHZ, ZEROPAGE_IO, W65C22_VIA, ACIA_6850, as the Hopper toolchain's Configuration.options does. | The BIOS sources depend on them and do not define them. | Change `AssemblerOptions.HopperSbcDefines`. |
| A4 | The assembler reimplements Hopper Assembly in C# from the Hopper compiler's source and the existing .asm files. Visibility is enforced as in Hopper (lower-case members are private to their unit and its `friend`s; the BIOS and all applets build). The size optimisations are in: 65opt's (small-method inlining, JMP-only redirection, `switch` jump tables) plus copying methods with one call into their caller and sharing far jumps, so every image is smaller than Hopper's (BIOS 7,951 vs 8,111 bytes). Copied code keeps debug information (`MethodSpan.InlinedInto`, symbols, line map) and the debugger steps over/out of it like a call. 65opt's rewrites of hand-written instructions (`LDA #0`+`STA` to `STZ` etc.) are not done (some are unsafe). | Correct code first, then size; the maintainer wants the BIOS to fit 8K. | Turn off optimisations in `ProgramOptimiser`/`Optimiser`. |
| A5 | `Applets/` at the root holds the living copies of the applets; `Interface/` holds the BIOS↔applet contract (BIOSInterface, ZeroPage, MemoryMap, Limits) used by both the new BIOS and the applets; `tests/TestData/` holds frozen copies of the original BIOS and applets for regression tests. | The maintainer asked for copies to move forward with; one shared contract keeps the BIOS and applets in step. | Move folders. |
| A6 | `Applets/Editor/Keyboard.asm` now `uses` Shared, Time and Serial (it called them without declaring them, so `dot.asm` did not build). | A real dependency bug. | Revert one commit. |

## New BIOS (branch `bios-clean`)

| # | Decision | Why | To undo |
|---|----------|-----|---------|
| B1 | A clean-room BIOS written only from `Docs/` (the maintainer's suggestion), binary-compatible with the existing applets. | Fixes the review's findings by design. | - |
| B2 | It targets the plain 65C02 (no RMB/SMB/BBR/BBS) and aims for an 8K ROM at 0xE000 (56K RAM with the 56K CPLD image). | Runs on any 65C02; leaves the most RAM for applets. | Rebuild with CPU_65C02S / ROM_16K. |
| B3 | It may use its own EEPROM file-system format (documented in Docs/FileSystem.md). | The old format has the bugs found in the review; applets are uploaded fresh anyway. | Existing EEPROM contents would need reformatting either way. |

## Overnight

Decisions made during the night are added below.

| # | Decision | Why | To undo |
|---|----------|-----|---------|
| O1 | A fourth child session (branch `ide-asm`) hardens the assembler: encoding tests against an independent assembler (ca65), unit tests for every language construct, Hopper's remaining size optimisations (small-method inlining, switch jump tables), Hopper's private/friend visibility check, and a listing file. | Makes the assembler trustworthy and closes the 5% size gap with Hopper's output. | Do not merge `ide-asm`. |
| O2 | The project goal, from the maintainer's message, is written into CLAUDE.md: every applet in Applets/ builds in the IDE and runs on the emulator under the new BIOS, modifying applets where needed. The bios-clean and ide-app sessions were told. | So every session works toward the same end state. | - |
| O3 | Second goal, from the maintainer: once everything runs, optimise for size (new BIOS in 8K) and speed (applets faster). Speed is measured with cycle-count benchmarks of real applet work in the emulator before and after each optimisation; size and cycle numbers are reported per change. | Optimising without measurement wastes effort; cycle counts in the emulator are exact and repeatable. | - |
| O4 | The scheduled overnight check-in (hourly at :18) merges finished child branches into ide-foundation after `dotnet test` passes, answers child questions, and hands out next tasks. A one-off check-in at 11:00 UTC also remains (deleting it was blocked by a permission check); it is harmless. | Keeps the work moving without the maintainer. | Delete the scheduled tasks. |
| O5 | Merged `ide-app` into ide-foundation (all 183 tests pass): the Avalonia IDE with editor, build, console, debugger, applet upload. Its `\xHH` escape fix in the assembler's lexer came with it (EDIT needs it for VT100 sequences). | Verified by test run and screenshots. | Revert the merge. |
| O6 | The emulated board's RAM is chosen from the BIOS ROM's start address: 0xE000 (8K ROM) → 56K RAM, 0xC000 (16K) → 48K, else 32K, matching the CPLD images in Docs/Hardware.md. Asked the app session to make it so (it was always 32K). | Gives applets the memory the real board would. | A setting could override it. |
| O7 | Next task for the app session: a GitHub release workflow like Wren's (tests, self-contained win-x64 zip when release notes reach main), then its own list of remaining features. | The maintainer runs the IDE on Windows; a zip with nothing to install is how Wren ships. | Delete the workflow file. |
| O8 | Merged the release and CI workflows (after Wren's). CI runs `dotnet test` on windows-latest for every push and pull request. **Merging ide-foundation into main will publish the pre-release v0.1.0-alpha.1 automatically**, because its release notes (Docs/ReleaseNotes/v0.1.0-alpha.1.md) arrive on main with it. | One zip, nothing to install, as with Wren. | Delete or rename that notes file before merging if you don't want a release yet. |
| O9 | No licence file was added: the repo has none, so the About box no longer claims MIT. Recommendation: MIT, like Wren — but it is your choice. | A licence is the owner's decision. | Add LICENSE. |
| O10 | The emulated board's RAM follows the BIOS ROM (Debug → RAM → Automatic, the default; 32/48/56K can be forced). | See O6. | - |
| O11 | Copying a PC file onto the emulated board (Tools → Copy File to Board…) uses a small applet, `Applets/Tools/receive.asm` (RECEIVE NAME, hex over serial, 334 bytes), not a new BIOS shell command. Applet arguments are set with Debug → Applet Arguments…. | Keeps the BIOS small for the 8K goal; works with any BIOS that keeps the Interface contract. | Add a BIOS command later if wanted. |
| O12 | The assembler session's size optimisations make every image smaller than Hopper's (BIOS 7,951 vs Hopper's 8,111 bytes; CC 23,108 vs 24,351). One of them copies a method called from a single place into its caller, which hid methods from the debugger (5 IDE tests failed), so the merge was held back. Decision: optimised code must stay debuggable: copied methods keep a symbol and a method span so breakpoints, stepping and the call stack still show them. Sent back to the assembler session. | Debugging is the point of the IDE; size must not cost it. | - |
| O13 | **For you:** no FASTCODE option yet. Candidates from the assembler session: (1) copy small hot methods into every caller (bigger, faster); (2) keep far branches long instead of sharing one JMP (+3 bytes, −1 cycle each); (3) align hot loops so their branches don't cross a page (padding bytes; the only one with a measurable effect on BIOS timings). Recommendation: (3) for the BIOS's I2C/EEPROM loops once the new BIOS is in, measured with the cycle benchmarks. Also: timing-critical code (bit-banged I2C, delay loops) gets faster under optimisation; such methods may need `noopt` for real hardware. | Speed options trade size; your call. | - |
| O14 | Fixed in the living applets (allowed by the goal): CC's `emitAllFunctions` now clears functionFlags before `main` (Func.c failed with Error 0x14), and two C samples were wrong for CC (Args.c used `NULL`, CC's keyword is `null`; Test.c passed a character to printf). With these, every C sample compiles and runs under CC, and the VM samples assemble with VASM and run on VM, in the IDE's emulator. | Real bugs in the applets and samples, found by the end-to-end tests. | Revert the commits. |
| O15 | Merged `ide-asm` (all 380 tests pass): size optimisations with debug info kept for copied code (breakpoints, F10/F11/Shift+F11 and the call stack follow inlined methods), encoding tests against ca65, language tests, Hopper's visibility check, listing files. It also fixed a real stepping bug (F11 after an interrupt returned to the same line). | See O12. | Revert the merge. |
| O16 | Next for the app session: read both EEPROM layouts in Board Files (old BIOS and new BIOS), a listing view (View → Listing, .lst output), and a cycle profiler (Debug → Profile: cycles per method while running) to guide the speed work. | The profiler is how speed work finds its targets; the new BIOS changes the file system layout. | - |
| O17 | Merged the cycle benchmarks (BenchmarkRunner, reusable for any BIOS); the assembler session is finished. The BIOS session will run the same benchmarks on the new BIOS. | Measured speed work (O3). | - |
| O18 | Merged the new BIOS (`bios-clean`) into ide-foundation. In the one conflict (both branches had fixed "methods named only in data tables" in the assembler) ide-foundation's version was kept. `BIOS/EEPROM.asm` now declares `friend File` because the assembler enforces Hopper's private rule. Applet compatibility was reached with BIOS changes only (NextStream at end of file, MemAllocate/MemFree keep IDY). | The first goal is met: every applet builds in the IDE and runs under the new BIOS. | Revert the merge. |
| O19 | Merged the BIOS session's next chunk: two hardware bugs found by its own review fixed (GPIO PinWrite on port B could set the I2C output bits and break the EEPROM bus; FileExists/FileDir during a save could corrupt the file system), BIOS cycle benchmarks that fail on a >10% regression, and faster EEPROM reads and heap clearing (applet loads and compiles ~22% fewer cycles; table in Docs/BIOS.md). | Measured speed work; keeps the 8K limit (a test fails if the BIOS stops fitting). | Revert the merge. |
| O20 | Merged the app session's support for both EEPROM layouts (Board Files detects the new BIOS's "HF1" layout or the old one) and an uploader that works with both BIOSes (the new BIOS's HEX command prints nothing until done, so the IDE deletes any old copy first and judges success from the prompt). | The IDE must work with the new BIOS, its default. | Revert the merge. |
| O21 | Merged the BIOS session's benchmarks (now run on both BIOSes) and a fix: HEX over an existing file failed with ILLEGAL FILENAME after the Y/N question. The new BIOS's HEX now prints "SEND HEX:" when ready. Its MEM says "BYTES FREE". | Correctness done; speed measured (table above). | Revert the merge. |
| O22 | Merged the BIOS's last speed chunk (unrolled EEPROM byte writes −4.7% on saves; a fast 32-bit divide for divisors < 256, DIR −19%). BIOS 6,859 bytes. The I2C clock-high time is ≥ 1.1 µs everywhere (24AA512 needs 0.6 µs). BIOS speed work stops here; the BIOS session moves on to making the applets themselves faster (VM interpreter, CC), measured the same way. | Further BIOS gains need more ROM; the applets are where the remaining time goes. | - |
| O23 | Merged the profiler (Debug → Profile: cycles and calls per method, inlined code shown as "X (inlined in Y)", 10–20% emulator overhead). Next for the app session, then it stops: run the applet workflow tests on both BIOSes; File → New Applet / New ROM Program templates; a Help → Quick Reference window (language summary and system calls, from Docs/). | Makes the IDE usable for writing new applets, which is the point once the old ones run. | - |
| O24 | Merged the BIOS's final speed chunk (unrolled LongAdd/LongSub: VM NOEL −5%; FORMAT no longer slower than the old BIOS). BIOS speed work is finished (remaining ideas < 3% each); the table in the status section is final for the BIOS. | Diminishing returns. | - |
| O25 | The VM tools HexDump.VMA and Capture.VMA passed a FILE* by setting only the low byte of ZP.NEXT; the new BIOS checks all four bytes (the contract says NEXT = FILE*), so they printed or saved nothing. Fixed in the applets (they now clear NEXT1-3); the BIOS stays strict. | The applets were wrong by the documented contract. | Make the BIOS check only NEXT0 (a few bytes smaller). |
| O26 | Merged the BIOS's I2C speed-up: SCL is driven with DEC/STX on DDRB (X holds DDRB read at the start of each byte, so GPIO pin directions on PB2-PB7 are kept), with SCL high ≥ 1 µs and low ≥ 1.3 µs at 8 MHz (the 24AA512 needs 0.6/1.3 µs). Applet loads ~11% faster. Profiling showed applet-side changes would each gain < 3%, so the applets were left as they are. The BIOS session is finished. | Load time was the lever. **Real-hardware note:** the I2C timing margins are within spec but tight on the low phase (1.3 µs); worth checking on your board. | Revert the merge. |
| O27 | Merged the app session's last tasks: File → New Applet… / New ROM Program… templates (an applet outside Applets/ gets a one-time copy of Applets/System and Interface beside it) and Help → Quick Reference (Docs/Assembler.md and Docs/API.md shown in the IDE; F1 looks up the word under the caret). The app session is finished. | Makes writing new applets in the IDE straightforward. | Revert the merge. |
