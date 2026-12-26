# int_shared: the sessions every int plays

One set of sessions for Integer BASIC on the Hopper 6502, on Reggie, on
the Altoid-86 and on Ken's Pi. Each is a text file: what is typed, and
what the console should say.

| Where | The folder | Played by |
|---|---|---|
| TTLSim | `Ida/Samples/int_shared` | `IntSharedTests` in `Reggie16.Asm.Tests`: Reggie, the Altoid-86 (Base and moded), the Pi |
| 6502BIOS | `tests/TestData/int_shared` | `IntSharedTests` in `Hopper6502.Bios.Tests`: `int` and `int6502` |

**The two folders are the same, file for file**: a change to one is
copied to the other. `The6502sCopyIsTheSame` in TTLSim compares them
where both clones stand side by side.

## A session

```
DIM again: the last array made may be DIMmed again.

   |>10 DIM A(5)
   |>LIST
  L|   10 DIM A(5)
   |>RUN
6  |0
K  |5
   |*** DIM ERR
   |\aSTOPPED AT 10
   |>INPUT B
   |?\i42
   |>
```

- A line with `|` in its fourth column is the console's. Every other line
  is a remark, but for the two below.
- What follows the prompt `>` at the start of a line is typed, and Enter
  after it. The next line is typed only when the console reads as the
  session says up to there.
- The last line is the bare prompt.

| In the text | Means |
|---|---|
| `\i` | What follows is typed: a reply to INPUT, a line AUTO numbers, a prompt that is not at the start |
| `\a` | The bell |
| `\e` | Escape |

| In the first three columns | Means |
|---|---|
| `6` | Only the 6502 says or is typed this |
| `K` | Only Ken's int does: Reggie, the Altoid-86, the Pi |
| `L` | A listing: blanks outside quotes are not compared |
| `F` | A line of the file named by the `FILE:` line above it, on the disk before int starts |

- A typed line may come back in capitals or as typed.
- CR is not compared.

`NOT YET ON KEN: <why>` on a line of its own says that Ken's int does not
do this yet. Ken's tests then fail if the session *passes*, so the mark
comes out with the work that makes it pass.

## What is not here

A session belongs here when both ints should do it. What only one machine
has stays in its own tests:

- Ctrl+C and `CON`, whose moment is the machine's.
- `HIMEM:` and `LOMEM:`, whose addresses are, and what a small memory
  refuses.
- The limits: the length of a line, brackets in brackets, how many
  variables.
- `RND`'s numbers, the speed, the benchmarks, the pins themselves.
- The names SAVE gives files: lower case on the 6502, as typed on Ken.
