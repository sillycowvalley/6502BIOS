# Running a child program and getting control back

Prototype on branch `claude/chain-call-research`. Not merged.

## Recommendation

**Take A, the chain queue.** It is small (+126 ROM bytes), cheap (about 0.3 M cycles, 22-26 ms,
per round trip) and already runs `time cc hello` with cc's own chain to asm nested inside.

**Do not take B, true call and return.** Every call writes the parent's RAM to the card and
reads it back: about 105 cycles a byte. That is 0.2 to 0.4 s for cc-sized parents. It also
has to refuse a parent with an open file, and it wears the card.

## Measured (v2 board, 14 MHz)

| | A: chain queue | B: call / return |
|---|---|---|
| ROM | +126 bytes (7,408 -> 7,534). 652 bytes free | Not built. Estimate +250-350 bytes |
| Round trip | 0.30 M cycles (22 ms), `time pwd` against `pwd`. 0.36 M (26 ms), `time cc hello` against `cc hello` | About 105 cycles a byte. 1 KB parent (`time`): about 0.12 M (9 ms). cc (24.7 KB code, plus heap): at least 2.6 M (185 ms). 8 KB: 0.9 M (63 ms). 32 KB: 3.4 M (244 ms). Full 54 KB: 5.7 M (406 ms) |
| RAM | 0 bytes of user RAM. Queue 120 bytes at `0x0648` (was 64 at `0x0680`), 2 bytes at `0x0637` | 0 bytes of user RAM. A card file per nesting level, up to 54 KB each |
| Applet changes | Parent rebuilds its state from a resume line. `time` is 1 file, about 250 lines | Parent calls one routine. It must close its files first |

B's figures come from `swap N` (`Applets/SysCallTest/Swap.asm`): save N pages from `0x0B00` with
FileAppendStream, FileLoad them back, delete the file. They do not count zero page, stack or the
child's own load, so B's real cost is a little higher.

## What breaks

| Case | A: chain queue | B: call / return |
|---|---|---|
| Ctrl-C in the child | Drops every queued line: `time` prints nothing | Parent comes back. Fine |
| Error in the child | Next queued line still runs. Good for `time`. Bad for "compile and run": a stale program would run | Parent gets the error and decides |
| Child that chains | Works: its lines go ahead of the parent's resume line (tested) | Unclear: run its line before or after the parent? |
| Child that calls | Works the same way, as deep as 120 bytes of queue allow | Works, but each level costs a save, a load and stack |
| Open files in the parent | Must be closed (the parent exits) | Must be closed: one FILE*, one save at a time. BIOS must refuse otherwise |
| Echo | The resume line shows at the prompt: `/c $ time -r 0000087E` | Nothing shows |
| Power off mid-call | Nothing left | A stale image file on the card |

## How A works (prototype)

- `Chain` adds its line **after the lines this program already queued**, and **ahead of the lines
  that were waiting when it started**. So a parent queues `child args`, then `parent -r state`.
- An empty line cancels this program's own lines only. It used to replace the one pending line.
- The shell reads the first line, then removes it from the queue before the program runs.
- A break drops the whole queue, as before.

`time cc hello` runs as:

```
/c $ time cc hello
/c $ cc hello
/c $ asm hello.asm
/c $ time -r 00000944
real 0.22
```

## Exit status

Neither approach has one today: a program just returns, and the shell shows `LastError`.

- For A, keep it simple. "Compile and run" should be `asm -r`: asm chains the program itself
  only when it succeeds. No exit status is needed.
- If an exit status is wanted later, the shell can keep the child's `LastError` in a BIOS byte
  that the resume line reads. `time` could then print it, as Ken's `time` returns the command's
  status.

## Open issues for A

- Hide the resume line's echo (for example a line flagged quiet by `Chain`).
- Ctrl-C drops the parent's resume line too. Ken's `time` behaves the same (both are killed).
