# Hopper SBC v2 board proof

The bench script that proves the BIOS and the applets on the real board, after the bring-up
([HopperSBCv2_Bring_Up.md](HopperSBCv2_Bring_Up.md)). It checks:

- the can and the BIOS build: the 14.7456 MHz can with `hopper-bios-14mhz.bin`, the 1 ms tick
  right (Part 2);
- every applet and benchmark on the board, each timed with `time`, against the emulator's
  prediction (Parts 3 to 8);
- the IDE's Real Board Console tools not yet tried on hardware: Log to File with timestamps, Send File, Send
  Program to SBC (Parts 1, 8 and 9);
- other CompactFlash cards, makes and sizes (Part 10).

Each step is one action. A command goes in its own box: type it, then press **Enter**. Under it:
what the screen shows, and how long it takes.

## What you need

- The board as the bring-up left it: BIOS 1.12 in the ZIF, the card filled by Install /bin and
  Install /usr, J1 fitted, U6 burnt from `GAL\HSBC2_STB_CF4.jed` (the CF counts 4 rises;
  the predictions are for it).
- The FTDI cable, and the PC with the Hopper 6502 IDE.
- A stopwatch (the phone's).
- For Part 10: each other CompactFlash card to try, whose contents can be lost.

About 30 minutes for Parts 1 to 9; about 5 minutes for each card in Part 10.

## The predictions

What `time` prints on the emulated board (14.7456 MHz, the card Install /bin and Install /usr
make), from `BoardProofTests` (`tests/Hopper6502.App.Tests`). The board should print the same
to within 0.02 s, except where it reads many files from the card (the builds: `asm`, `cc`,
`pas`, `vasm`, `folio`'s load): the emulated card answers at once, a real card takes its own
time, so those may take longer. How much longer is one of the things this script finds out.
The CF7 column is for U6 burnt from `HSBC2_STB_CF7.jed`: only what reads or writes the card differs.
On the author's board and card, with CF4 and CF7: `time cc sieve` 0.84 and 0.91, `time cc mandel`
1.11 and 1.18, `time du /usr` 2.55 and 2.90; `time mku` 1.38 with CF4 (the emulator 1.27). The card
adds its own time (about 0.07 s to each build, 0.36 s to `du`), and CF4 saves what the emulator
says.

| Part | Folder | Command | `real` predicted (s), U6 CF4 | U6 CF7 |
|---|---|---|---:|---:|
| 2 | `/usr/src/int` | `time int sieve.int` | 77.61 | 77.61 |
| 3 | `/usr/src/asm` | `time asm sieve.asm sieve` | 1.04 | 1.14 |
| 3 | | `time sieve` | 0.73 | 0.73 |
| 3 | | `time asm fibo.asm fibo` | 0.88 | 0.96 |
| 3 | | `time fibo` | 0.02 | 0.02 |
| 3 | | `time asm mandelbrot.asm mandelbrot` | 0.85 | 0.92 |
| 3 | | `time mandelbrot` | 2.94 | 2.94 |
| 3 | | `time asm nrl.asm nrl` | 0.98 | 1.07 |
| 3 | | `time nrl` | 0.14 | 0.15 |
| 3 | | `time asm crunch.asm crunch` | 1.03 | 1.12 |
| 3 | | `time crunch` | 1.99 | 1.99 |
| 4 | `/usr/src/c` | `time cc sieve` | 0.77 | 0.83 |
| 4 | | `time sieve` | 0.68 | 0.68 |
| 4 | | `time cc fibo` | 0.55 | 0.61 |
| 4 | | `time fibo` | 0.03 | 0.03 |
| 4 | | `time cc mandel` | 1.02 | 1.09 |
| 4 | | `time mandel` | 2.46 | 2.46 |
| 4 | | `time cc crunch` | 0.66 | 0.73 |
| 4 | | `time crunch` | 1.75 | 1.76 |
| 5 | `/usr/src/vasm` | `time vasm sieve` | 0.08 | 0.09 |
| 5 | | `time sieve` | 4.88 | 4.89 |
| 5 | | `time vasm mandel` | 0.07 | 0.08 |
| 5 | | `time mandel` | 4.60 | 4.61 |
| 5 | `/usr/src/folio` | `time vm sieve` | 4.86 | 4.86 |
| 6 | `/usr/src/pas` | `time pas sieve` | 0.91 | 0.99 |
| 6 | | `time sieve` | 0.78 | 0.78 |
| 6 | | `time pas nrl` | 0.73 | 0.80 |
| 6 | | `time nrl` | 0.09 | 0.10 |
| 6 | `/usr/src/int` | `time int fibo.int` | 1.93 | 1.93 |
| 6 | `/usr/src/gibl` | `time gibl nrl.bas` | 4.46 | 4.46 |
| 6 | | `time gibl prime.bas` | 0.91 | 0.92 |
| 6 | | `time gibl mandelbrot.bas` | 86.53 | 86.53 |
| 7 | `/` | `time hvm /sieve` | 7.4 (Benchmarks/README.md, Hopper) | |
| 9 | `/` | `time ls /usr/src/c` | 0.05 | 0.05 |

If every `real` on the board is about **1.47 times** the prediction, the board runs the 10 MHz
build (`hopper-bios-10mhz.bin`); about **1.84 times**, the 8 MHz build. Part 2 tells which.

## Before you start: build two programs

In the Hopper 6502 IDE, before you connect.

1. **Debug** -> **Board** -> **Hopper 6502 SBC v2**.
2. **File** -> **Open** -> `Applets\dot.asm`.
3. Press **F7**. Messages shows the build done; `dot.hex` is beside `dot.asm`.

(The Hopper program in Part 7 is built when it is sent.)

## Part 1: connect, and log everything

The log file is what you paste back: it holds every line, each with the PC's time.

1. Board on. FTDI cable on H1, black at pin 1. Its USB end into the PC.
2. **Tools** -> **Real Board Console**.
3. Pick the cable's COM port. Click **Connect**.
4. **Shift + right-click** in the console. Tick **Timestamp Log Lines**.
5. **Shift + right-click** in the console. Click **Log to File...**. Save it as offered
   (`hopper-` and the date). Note where it went.

## Part 2: the can and the BIOS

1. Look at the can in X1. Write down what its top line says (for example `14.7456`).
2. Look at J1. Write down: shunt **on** or **off**.
3. Press SW1 (reset). The screen shows, in under a second:

   ```
   system ready 1.12
   memory 54526 bytes free
   disk 32385024 bytes free
   / $
   ```

   (The disk figure is less if you have saved files of your own.)

4. Type:

   ```
   ver
   ```

   Shows `BIOS 1.12`. Under a second.

5. Type:

   ```
   cd /usr/src/int
   ```

6. Get the stopwatch ready. Type the next line, but do not press Enter yet:

   ```
   time int sieve.int
   ```

7. Press **Enter** and start the stopwatch together. D2 (green) lights.
8. Wait. The screen shows `10 ITERATIONS`, then after about 77 seconds:

   ```
   1899 PRIMES
   real 77.61
   ```

9. Stop the stopwatch when D2 goes dark. Write down the stopwatch's seconds.

| `real` says | Stopwatch | It means |
|---|---|---|
| about 77.6 | about 77 | right: the 14.7456 MHz can and `hopper-bios-14mhz.bin` |
| about 114 | about 77 | the 10 MHz build on the 14.7456 MHz can: burn `hopper-bios-14mhz.bin` |
| about 143 | about 77 | the 8 MHz build on the 14.7456 MHz can: burn `hopper-bios-14mhz.bin` |
| about 77.6 | more than 79 | the can is slower than 14.7456 MHz (the time is right in cycles, not seconds) |

Paste back: the can's top line, J1 on or off, the stopwatch's seconds.

## Part 3: the assembly benchmarks (asm)

Each is assembled on the board by `asm`, then run.

1. Type:

   ```
   cd /usr/src/asm
   ```

2. Type:

   ```
   time asm sieve.asm sieve
   ```

   Shows `sieve: 290 bytes`, `real 1.04`. About 1 second.

3. Type:

   ```
   time sieve
   ```

   Shows `10 iterations`, a blank line, `1899 primes`, `real 0.73`. Under a second.

4. Type:

   ```
   time asm fibo.asm fibo
   ```

   Shows `fibo: 92 bytes`, `real 0.88`. About 1 second.

5. Type:

   ```
   time fibo
   ```

   Shows `Fibo (16) = 987`, `real 0.02`. At once.

6. Type:

   ```
   time asm mandelbrot.asm mandelbrot
   ```

   Shows `mandelbrot: 794 bytes`, `real 0.85`. About 1 second.

7. Type:

   ```
   time mandelbrot
   ```

   Shows the Mandelbrot picture (25 lines of `.,'~=+:*$O`), `real 2.94`. About 3 seconds.

8. Type:

   ```
   time asm nrl.asm nrl
   ```

   Shows `nrl: 237 bytes`, `real 0.98`. About 1 second.

9. Type:

   ```
   time nrl
   ```

   Shows `Noel's RetroLab Benchmark`, ten dots, `500500`, `real 0.14`. At once.

10. Type:

    ```
    time asm crunch.asm crunch
    ```

    Shows `crunch: 391 bytes`, `real 1.03`. About 1 second.

11. Type:

    ```
    time crunch
    ```

    Shows `Starting:`, the primes `1 2 3 5 7` ... `991 997`, a beep, `Finished.`, `real 1.99`.
    About 2 seconds.

## Part 4: C (cc)

Each is compiled on the board by `cc`, which chains to `cc2` and `asm`.

1. Type:

   ```
   cd /usr/src/c
   ```

2. Type:

   ```
   time cc sieve
   ```

   Shows `Compiling sieve.c`, `Wrote sieve.asm`, `sieve: 512 bytes`, `real 0.77`. About 1 second.

3. Type:

   ```
   time sieve
   ```

   Shows `10 iterations`, a blank line, `1899 primes`, `real 0.68`. Under a second.

4. Type:

   ```
   time cc fibo
   ```

   Shows `fibo: 222 bytes`, `real 0.55`. Under a second.

5. Type:

   ```
   time fibo
   ```

   Shows `Fibo (16) = 987`, `real 0.03`. At once.

6. Type:

   ```
   time cc mandel
   ```

   Shows `mandel: 1195 bytes`, `real 1.02`. About 1 second.

7. Type:

   ```
   time mandel
   ```

   Shows the Mandelbrot picture, `real 2.46`. About 2.5 seconds.

8. Type:

   ```
   time cc crunch
   ```

   Shows `crunch: 648 bytes`, `real 0.66`. Under a second.

9. Type:

   ```
   time crunch
   ```

   Shows `Starting:`, the primes, `Finished.`, `real 1.75`. About 2 seconds.

## Part 5: the VM (vasm, vm) and Folio

1. Type:

   ```
   cd /usr/src/vasm
   ```

2. Type:

   ```
   time vasm sieve
   ```

   Shows `VM Assembler v1.0`, `sieve Created`, `real 0.08`. At once.

3. Type:

   ```
   time sieve
   ```

   Shows `10 iterations`, a blank line, `1899 primes`, `real 4.88`. About 5 seconds.

4. Type:

   ```
   time vasm mandel
   ```

   Shows `mandel Created`, `real 0.07`. At once.

5. Type:

   ```
   time mandel
   ```

   Shows the Mandelbrot picture, `real 4.60`. About 5 seconds.

6. Type:

   ```
   cd /usr/src/folio
   ```

7. Type:

   ```
   folio sieve
   ```

   Shows `folio: sieve, 0 functions` (or `1 function` if you have done this before), then `>`.

8. Type:

   ```
   load sieve.fol
   ```

   Shows `main: 157 bytes`, then `>`. At once.

9. Type:

   ```
   quit
   ```

   Shows the prompt `/usr/src/folio $`.

10. Type:

    ```
    time vm sieve
    ```

    Shows `10 iterations`, a blank line, `1899 primes`, `real 4.86`. About 5 seconds.

## Part 6: Pascal (pas), Integer BASIC (int) and GIBL (gibl)

1. Type:

   ```
   cd /usr/src/pas
   ```

2. Type:

   ```
   time pas sieve
   ```

   Shows `Compiling sieve.pas`, `Wrote sieve.asm`, `sieve: 491 bytes`, `real 0.91`. About 1 second.

3. Type:

   ```
   time sieve
   ```

   Shows `10 iterations`, `1899 primes`, `real 0.78`. Under a second.

4. Type:

   ```
   time pas nrl
   ```

   Shows `nrl: 196 bytes`, `real 0.73`. Under a second.

5. Type:

   ```
   time nrl
   ```

   Shows `..........500500`, `real 0.09`. At once.

6. Type:

   ```
   cd /usr/src/int
   ```

7. Type:

   ```
   time int fibo.int
   ```

   Shows `FIBO (16) = 987`, `real 1.93`. About 2 seconds.

8. Type:

   ```
   cd /usr/src/gibl
   ```

9. Type:

   ```
   time gibl nrl.bas
   ```

   Shows `S`, ten dots and `10000`, `E`, `Time: 44.3 seconds`, `real 4.46`. About 4.5 seconds.
   (GIBL's own `Time:` line reads ten times the seconds: it was written for another clock.)

10. Type:

    ```
    time gibl prime.bas
    ```

    Shows `Find Prime numbers..` and `Upper limit ?`.

11. Type:

    ```
    100
    ```

    Shows the primes `1 2 3 5 7` ... `97` in rows of ten, `Found 26 primes.`, `real 0.91`.
    About 1 second.

12. Type:

    ```
    time gibl mandelbrot.bas
    ```

    Shows `Mandelbrot - Gordon's TinyBasic - Integers`, `Start`, the picture line by line,
    `Finished`, `Time: 864.8 seconds`, `real 86.53`. About 87 seconds: a long run, the board's
    soak test.

## Part 7: Hopper, from the IDE

The IDE builds the Hopper program and sends it with its VM.

1. **View** -> **Hopper Mode**.
2. **File** -> **Open** -> `Benchmarks\Sieve.hs`.
3. Press **Ctrl+F5**. The status line shows it sending; then the IDE types `hvm /sieve`. The
   screen shows `10 iterations` and `1899 primes`, then the prompt. About 10 seconds in all.
4. Click in the console. Type:

   ```
   time hvm /sieve
   ```

   Shows `10 iterations`, `1899 primes`, `real 7.4` or near it. About 7 seconds.

5. **View** -> **Hopper Mode** (off again).

## Part 8: EDIT, and the console's Send File

1. Type:

   ```
   cd /
   ```

2. Type:

   ```
   edit /typed.c
   ```

   The screen clears. The bottom line shows `Not found.` and `Ln:1/1`. Under a second.

3. **Shift + right-click** in the console. Click **Send File...**. Pick
   `Applets\C\Samples\hello.c`. The text appears in the editor, three lines:

   ```
   void main() {
       printf("Hello World!\n");
   }
   ```

   The bottom line shows `*Ln:4/4`. About 1 second.

4. Press **Ctrl+K**, then **D** (save and leave). The prompt `/ $` comes back. Under a second.
5. Type:

   ```
   cmp /typed.c /usr/src/c/hello.c
   ```

   Shows nothing, then the prompt: the two files are the same.

6. Type:

   ```
   edit /typed.c
   ```

   The editor shows the three lines again.

7. Press **Ctrl+K**, then **Q** (leave without saving). The prompt comes back.

8. Type:

   ```
   rm /typed.c
   ```

## Part 9: the commands, man, and Send Program (dot)

Each of these takes under a second.

1. Type:

   ```
   cp /usr/src/c/sieve.c /test.c
   ```

2. Type:

   ```
   wc /test.c
   ```

   Shows `39  137  964 /test.c` (with more spaces).

3. Type:

   ```
   grep flags /test.c
   ```

   Shows 8 lines with `flags` in them.

4. Type:

   ```
   head /test.c
   ```

   Shows the first 10 lines of the sieve, from `// The BYTE sieve`.

5. Type:

   ```
   mv /test.c /proof.c
   ```

6. Type:

   ```
   cmp /proof.c /usr/src/c/sieve.c
   ```

   Shows nothing: the same.

7. Type:

   ```
   rm /proof.c
   ```

8. Type:

   ```
   mkdir /proof
   ```

9. Type:

   ```
   rmdir /proof
   ```

10. Type:

    ```
    time ls /usr/src/c
    ```

    Shows the folder's files in columns (`args.c` ... `zp.c`, and the programs Part 4 made),
    `real 0.05`.

11. Type:

    ```
    man echo
    ```

    Shows the page: `ECHO(1)`, `NAME`, `SYNOPSIS`, `DESCRIPTION`, `SEE ALSO`, the headings in bold.

12. In the Real Board Console, click **Send Program to SBC...**. Pick `Applets\dot.hex`. It types
    `hex dot` and sends it: a row of dots, then the prompt. A few seconds.
13. Type:

    ```
    dot
    ```

    The screen clears; a `*` in the middle.

14. Press the arrow keys. The `*` moves.
15. Press **Esc**. Shows `Goodbye!` and the prompt.
16. Type:

    ```
    rm dot
    ```

17. **Shift + right-click** in the console. Click **Stop Log**.

Paste back: the log file (attach it), and the notes from Part 2.

## Part 10: another CompactFlash card

For each card. It erases the card. Have the log running (Part 1, steps 4 and 5) with a new file
for each card.

1. Write down the card's make, its size, and the model on its label.
2. Board off. Card out of the adapter. The other card in.
3. Board on. Press SW1. Shows:

   ```
   system ready 1.12
   memory 54526 bytes free
   disk not formatted
    $
   ```

   (A card with a file system from this BIOS shows `disk ... bytes free`. `disk not found`:
   stop, and paste the screen.)

4. Type:

   ```
   format
   ```

   Shows `format disk (y/n)?`.

5. Type `y`. The prompt `/ $` in under a second.
6. Type:

   ```
   mem
   ```

   Shows `memory 54526 bytes free` and `disk 33389568 bytes free` for a card of 32 MB or more;
   less for a smaller one. (`df` would say `file not found`: it is in `/bin`, which is empty
   until step 7.)

7. In the Real Board Console, click **Install /bin**. Wait for the status line's `Installed`.
   About 15 seconds.
8. Click **Install /usr**. Wait for `Installed`. About 40 seconds.
9. Type:

   ```
   cd /usr/src/c
   ```

10. Type:

    ```
    time cc mandel
    ```

    Shows `mandel: 1195 bytes`, `real 1.02` (the emulator; this card's figure is the result).

11. Type:

    ```
    time mandel
    ```

    Shows the picture, `real 2.46`.

12. Type:

    ```
    cd /usr/src/pas
    ```

13. Type:

    ```
    time pas sieve
    ```

    Shows `sieve: 491 bytes`, `real 0.91` (the emulator).

14. Type:

    ```
    du /usr
    ```

    Shows a line for each folder of `/usr`, the last ending `/usr`. About 3 seconds.

15. Type:

    ```
    diskerr
    ```

    Shows `no disk error since reset`.

16. **Shift + right-click**. **Stop Log**.

When the last card is done, put your own card back and press SW1.

Paste back, for each card: its make, size and model, and its log file.

## If something is wrong

| Where | What | Look at |
|---|---|---|
| 2 | `real` 1.47 or 1.84 times the prediction | the wrong build in the ZIF: burn `hopper-bios-14mhz.bin` (board page, Downloads) |
| 2 | the stopwatch longer than `real` | the can (its top line), J1 |
| 3-9 | a `real` more than 0.05 s over its prediction, on a program's run (not a build) | paste it: the board and the emulator differ |
| 3-9 | a build much slower than predicted | expected to some degree (the real card's busy times); paste it |
| 3-9 | `disk error` | type `diskerr` at once and paste what it says |
| 8 | Send File's text arrives with letters missing | the cable's RTS/CTS; paste the screen |
| 9 | `bad hex` after Send Program | the cable or its RTS/CTS wires: **Send Program to SBC...** again |
| 10 | `disk not found` | the card is not in True IDE mode, or not seated: paste the screen |
| 10 | `disk error` at `format`, or a build fails | type `diskerr` and paste it: the card may not take SET FEATURES 0x01 (8-bit transfers) or be slow to answer |

## Open issues

1. **Not covered here:** the Reggie terminal's BREAK on the real board ([IDE.md](../../Docs/IDE.md#open-issues)).
   No program for the v2 board asks for it (`CSI ? 83 h`), and the v2 BIOS reads a BREAK as a 0
   byte, not a Ctrl+C, so there is nothing on the board to show it working. XMODEM is the v3
   board's.
2. **The predictions for the builds** (`asm`, `cc`, `pas`, `vasm`, `folio`'s load) assume a card
   that answers at once. Closes when Part 3's results show how far a real card is behind.
