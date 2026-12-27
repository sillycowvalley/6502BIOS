# pas: Pascal on the board

`pas` (in `/bin`, source `Applets/Pascal/pas.asm`) compiles a Pascal program to Hopper Assembly
in one pass, and `asm` ([Asm.md](../../../Docs/Asm.md)) makes the program:

```
/usr/src/pas $ pas sieve
Compiling sieve.pas
Wrote sieve.asm
sieve: 488 bytes
/usr/src/pas $ time sieve
10 iterations
1899 primes
real 0.78
```

`pas sieve` reads `sieve.pas` (`.pas` is added to a name without an extension), writes
`sieve.asm` beside it and asks the BIOS to run `@asm -d sieve.asm` when it is done (the `Chain` call,
a quiet line: [Shell.md](../../../Docs/Shell.md#chained-commands)), so one command makes the program,
and asm deletes `sieve.asm` once `sieve` is saved (after an assembly error it stays, so the line
asm names can be read). `pas -k sieve` keeps it (`@asm sieve.asm`).
`pas -r sieve` chains `@asm -rd sieve.asm`, which also runs it. An error stops the chain: pas says
where and what (`line 4: unknown name: FOO`), deletes the `.asm`, runs nothing and leaves the exit
status `Failed`. While `/.turbo.err` is there (`turbo` makes it before a compile) the error line
is also written to it, and turbo opens `edit` on that line (`man turbo`).

| Needs | Where it comes from |
|---|---|
| `pas` and `asm` in `/bin` | Install /bin ([IDE.md](../../../Docs/IDE.md#bin)) |
| The C runtime in `/usr/include/c` and the Pascal runtime in `/usr/include/pas` (below) | Install /usr ([IDE.md](../../../Docs/IDE.md#usr)) |
| The benchmarks in `/usr/src/pas` | Install /usr |

The language is Ken's Bucky Pascal (TTLSim's `Ida/Documentation/Ken_Pascal_Project.md`), which is
Turbo Pascal 3.0's: pas takes the part of it below, and the benchmarks' listings compile unchanged.

## The language it takes

- `program name;` (a `(input, output)` list is read and not used), then `const`, `type`, `var`,
  `procedure` and `function` sections in any order, then `begin ... end.`
- Types may be named (`type`): another name for a type, a record, an array type, an
  enumeration, a subrange (of up to 65535 values: `-26143..26143`).
- Enumerations `(Red, Green, Blue)`: their names are constants 0, 1, 2 ... (a byte); `Ord`,
  `Succ`, `Pred`, the relations, `for` and `case` take them; `Write` does not. Subranges
  `lo..hi` of integers, chars or an enumeration (`0..9`, `'A'..'Z'`, `Red..Blue`) are their
  base type, and their range is kept for an array's index.
- Types: `integer` (16 bits, signed), `longint` (32 bits), `real` (IEEE single precision, about
  7 digits: `System/Float.asm`), `boolean`, `char`, arrays, records and pointers. `packed` is
  read and not used.
- Arrays `array [index, ...] of` any type but a string: the index a subrange `lo..hi` of
  constants (a negative low bound allowed) or a named or unnamed ordinal type (`array [Colour]`,
  `array [char]`, `array [boolean]`); `[a, b]` is an array of arrays, and `x[i, j]` is `x[i][j]`.
- Records: `record field, ...: type; ... end` with fields of any type but a string, and a
  variant part last (`case [tag :] type of 1: (fields); 2: (fields) end`: each variant from the
  same offset, the record as long as the longest); up to 255 bytes.
- Pointers `^T` (`T` may be declared later in the same type section), `p^`, `nil`, `=` and
  `<>`; `New(p)` (`New(p, tag ...)` takes the whole record), `Dispose(p)`, `Mark(p)` and
  `Release(p)` (everything `New` took since the `Mark` given back). `New` stops the program with
  `out of memory` when the heap has no room.
- Sets `set of T` (`T` an ordinal type of values 0-255: `set of char`, of an enumeration, of
  `0..15`): `[a, b..c]`, `[]`, `+` (union), `-`, `*` (intersection), `in`, `=`, `<>`, `<=` and
  `>=` (subsets); variables, fields, value parameters (any set expression passed).
- A packed array of char (or any array of char) as a name: `:=` a string of its length (passed
  by value too), and compared with another of its size or a string of its length (`= <> < <= >
  >=`, byte by byte: `PRuntime.CompareN`).
- Text files: `var f : text`, `Assign(f, name)` (a string or a string variable), `Reset(f)`,
  `Rewrite(f)`, `Close(f)`; `Write(f, ...)` and `WriteLn(f, ...)` (chars, strings, arrays of
  char, integers, booleans, with widths); `Read([f,] v, ...)` (chars, integers, longints, reals: `[sign] digits [. digits] [e [sign] digits]`,
  and strings: the rest of the line, cut at the string's length), `ReadLn`, `Erase(f)` and
  `Rename(f, name)` (of a file that is closed),
  `Eof[(f)]`, `Eoln[(f)]`; a file's buffer variable `f^` (`input^` too: the character reading is
  at, a space at a line's end), `Get(f)`, and `f^ := c; Put(f)` (one `f^` to write, for all files);
  `input` and `output` as `var` text arguments. Without a file (or with `input`, `output`) they are the console's: a
  line typed (echoed, backspace) is read from. A file is read whole when it is reset and written
  when it is closed (below).
- `label 1, 2;`, `1: statement` and `goto 1`, inside one routine (or the program's statements);
  from a routine to a label of the program's statements that is not inside a structured
  statement (pas starts a method `goL...` there; the stack goes back to the program's, and the
  routines' frames it leaves are not given back).
- `Exit` leaves the routine (a function with the value it has) or the program's statements;
  `Break` leaves the innermost `while`, `repeat` or `for` (8 deep at most); `Halt` ends the
  program, and `Halt(n)` with n not 0 ends it failed (exit status `0x02`, whatever n is: other
  values are the BIOS's errors).
- `overlay procedure` and `overlay function`: see [Overlays](#overlays).
- `with r, ... do`: the records' fields are names in the statement (the innermost record's
  first). A record whose address is worked out when the program runs (`with p^ do`,
  `with a[i] do`) has it kept for the statement: in the frame in a routine (2 bytes each, counted
  before the routine's statements), in zero page in the program's.
- Variables of any of these, the program's and a routine's own; parameters of any of them, by
  value (a copy) or `var`; `x.f`, `x[i]`, `p^` in any order (`t[2].inn.b`, `a[i]^.next`),
  read, written and passed as `var`; a whole array or record copied (`a := b`, of one size).
- Constants: numbers (decimal, `$1F` hexadecimal; past 32767 a longint), strings and characters
  (`'it''s'`, `#13`, `'a'#10'b'`), `TRUE`, `FALSE`, `MAXINT`, and expressions of them, worked out
  when compiling (`SIZE + 1`).
- Typed constants, `name : type = value;`: variables that start with a value, the program's or a
  routine's own (kept from call to call, as Turbo Pascal 3 keeps them): `string[n]`, integers,
  longints, chars, booleans, enumerations, and arrays of these (`array [1..3] of integer = (1, 2, 3)`,
  an array of arrays as lists in a list, an array of char also as a string of its length).
- `forward`: a routine's heading, then `; forward;`; its body later in the same section has
  the heading without parameters (`function IsEven;`). A heading never given its body is an
  error from asm (no method `pNAME`).
- Procedures and functions with value and `var` parameters, nested in the program, recursive; a
  function's result is set by assigning to its name. A `var` argument is a variable: a global, a
  local, another `var` parameter or an array element.
- Statements: `:=`, calls, `begin ... end`, `if ... then ... else`, `while ... do`,
  `repeat ... until`, `for ... := ... to | downto ... do`, `case ... of ... else ... end` (labels
  are constants, lists `1, 2:` and ranges `3..5:`; the selector an integer, char or boolean).
- Expressions: `+ - * / div mod`, `and or xor not` (on booleans as conditions, on integers bit by
  bit), `shl` and `shr` (integers; `shr` brings in 0s), `= <> < <= > >=`, brackets. An integer becomes a longint or a real where one is wanted; a real becomes an integer only through `Round` or `Trunc`.
- Real constants `1.5`, `2E3`, `2.5e-3` (a digit on both sides of the point), in a `const` too, and a whole number too long for a
  longint. They are rounded to the nearest real, to the bit unless the power of ten is large (then one unit in the last place), and are the same
  bits as `Read`, `Val` and an integer that becomes a real give (`PScale` does them all, in pas and in its programs).
  Too large is infinity (`inf`), too small 0.
- Strings: `string[n]` and `string` (`string[255]`) for the program's variables and a routine's,
  parameters (by value and `var`) and a function's result, each call with its own (recursion too); `:=` (a value too long keeps its first n characters), `+` (strings and chars),
  `= <> < <= > >=`, `s[i]` (a char, read and written; `s[0]` is the length), `Length`, `Copy`,
  `Pos`, `Concat`, `Insert(t, s, i)`, `Delete(s, i, n)`, `Write` with a width. `Str(x:w, s)` writes an
  integer, a longint or a real (`r:w:d`) into a string, and `Val(s, x, e)` reads one from it (`$` for hexadecimal): `e` is 0,
  or the place of the first character that is wrong (spaces are). A typed constant `string[n]` is a string variable too.
- Builtins: `Write`, `WriteLn` (strings, chars, integers, longints, booleans as `TRUE`/`FALSE`,
  reals; a field width `x:w`, worked out when the program runs if it is not a constant, and
  decimals `r:w:d`, a constant), `Trunc`, `Round` (a half away from 0), `Int`, `Frac` and `Sqrt` (reals; of a negative number: `nan`), `Chr`, `Ord`, `Odd`, `Abs`, `Sqr`, `Succ`,
  `Pred`, `Hi`, `Lo`, `Swap`, `UpCase`, `SizeOf` (of a type or a variable, a constant), `Random(n)` (0 to
  n - 1) and `Random` (a real from 0 up to 1), `Randomize`, `FillChar(v, n, c)`, `Move(a, b, n)` (the two
  may overlap), `Delay(ms)`, `ClrScr`, `ClrEol`, `GotoXY(x, y)` (the terminal's escape sequences), and
  the strings' above. `Mem[a]` reads a byte of memory as an integer and `Mem[a] := v`
  writes the low byte of an integer, char, boolean or enumeration (an address is an integer, or a
  constant such as `$C000`); `Millis` is the milliseconds since the board started, a longint. `KeyPressed` is
  true while a key waits, and `Read(Kbd, c)` reads keys into chars without showing them.
  `ParamCount` is the words after the program's name on its command line, `ParamStr(i)` word i
  (0: the name as typed; past the last, ''). `DirEntry(folder, n)` is the name of a folder's
  entry n (`''` the current folder; 0 the first; a folder's name with `/` after it; past the
  last, ''): asking for n + 1 after n carries on from n, so a listing from 0 up is quick.
  `ReadAt(name, block, v, n)` reads n bytes of the file `name` from byte `block * 256` into the
  variable `v` (any variable or element: the bytes go from its address on) and is the bytes read:
  fewer at the file's end, 0 past it or with no such file (the BIOS's `FileReadAt`; the file is
  not loaded whole, so it may be bigger than memory).
  `Chain(s)` (a Hopper extension: Turbo Pascal 3's `Chain` runs a program file) asks the shell to
  run the line `s` when the program returns, as if typed (the BIOS's `Chain`; a line that starts
  with `@` is quiet: [Shell.md](../../../Docs/Shell.md#chained-commands)). A line over 63
  characters, or one that does not fit the shell's queue, is refused, and the program then ends
  failed (`filename too long`). pasm chains `@join -d name.bin -p name.j` so ([P4.md](P4.md)).
  `IsBreak` is true once for each Ctrl+C (or NMI) since it was last asked, for a program that
  sets `Mem[$0644] := 0` (no break handler: [API.md](../../../Docs/API.md#break-handler)) to
  keep running.
- Comments are `{ }` and `(* *)`. `{$S+}` makes the code that follows small, `{$S-}` fast again
  (the default; see [Small code](#small-code-s)). `{$I-}` keeps a file's error (a `Reset` of a file
  that is not there: 1; a file that cannot be written at `Close`: 2) for `IOResult`, which gives the
  first one since it was last called and clears it; `{$I+}` (the default) says the error and stops
  the program. `{$I name}` reads the file `name` there (`.pas` added to a name without a `.`;
  an include cannot name another): see [Include files](#include-files-i-name). Standard names
  (`Mem`, `Exit`) may be declared again in the program. Any other directive (`{$A-}`) is read as a comment. Case does not
  matter in a name; the first 15 letters count. A ^Z ends the source, and CR LF line ends are taken.

Not taken yet (pas says `not taken yet` or `syntax error`): arrays of strings, strings in records, `file of`, typed constants of records, sets and
pointers, `Sin`, `Cos`, `ArcTan`, `Exp`, `Ln`, `byte`, type casts (`integer(c)`), `absolute`, `var` parameters without a type,
`^G` characters, `GetMem`, `MemAvail`, a `goto` to an outer routine's label, a `for` variable of an outer routine, a routine's variables declared after its routines.

## What it writes

A program, `program PasProgram`, that `uses` only the runtime units it calls (their `uses` lines
come last, when pas knows them). Each routine `f` is a method `pF()` (the name in upper case),
written when its body is read; the program's statements are `Hopper()`. Its strings follow the
method that uses them, after each other in one `const string sNNNN` (each ends in its 0, `\x00`;
a new one when a group would pass 255 bytes), and code names one as `(sNNNN+0xOO)`: asm keeps a
name and a declaration for each constant, so few of them leave it more room. A typed string constant is a
`const byte[] gNAME` (its length, then its characters); a typed number or array is a variable that
`PRuntime.Init` fills when the program starts, from `const byte[] cNNNN` tables of up to 128 bytes.

- **Globals in zero page**, from `0x70` to `0xDE`, as wide as their type, while it lasts (16
  bytes stay for hidden variables). The first 16 arrays, records and strings are a pointer there:
  `Hopper()` first takes their memory from the heap (`PRuntime.Alloc`, cleared) and keeps its
  address (an array's less its low bound's offset), so `a[i]` is that pointer plus `i` (times
  the element's width) in `ZP.IDY`: `[ZP.IDYL]` for a byte, `[ZP.IDYL], Y` for a wider element.
- **The data area** holds the rest: the scalars that zero page has no room for, and the arrays,
  records and strings after the first 16. pas gives each a fixed address, down from `0xD9F8`,
  so a scalar there is `LDA 0xD994` and an array's address is a constant (`LDA #0xC8`). The
  area is in the heap's top block: `Hopper()` claims it before anything else (`PRuntime.Claim`:
  of the empty heap, first fit, it takes all but the top block, then the top block, cleared,
  and gives the first back), and stops with `out of memory` if it cannot. A while's pointer loop
  takes only an array with a pointer in zero page: low in the heap, `a + v` cannot pass `0xFFFF`.
- **Frames for routines** (`CRuntime`'s: a 1 KB block of the heap, growing down): a function's
  result first, then the locals, then the parameters, at `[CRuntime.FP], Y`. A call moves `FP`
  down by the arguments' size, stores each argument there, and calls; the routine moves it down
  by its locals and back up by both (each move inline: `SEC`, `LDA CRuntime.FPL`, `SBC #n` ...).
  Recursion is not limited by the 6502 stack. A `var` parameter is the variable's address (2
  bytes): the routine loads it into `ZP.IDY` and works through `[ZP.IDYL]`, `[ZP.IDYL], Y`.
  After the locals come 2 bytes for each `for` limit and each `with` record kept (counted when
  the routine starts, read ahead to its end), then the parameters: the layout is fixed before the
  routine's first inner routine, so its variables must be declared before its routines.
- **The display**: a routine whose variables an inner routine uses keeps its frame in zero page
  for that level while it runs (`LDA 0x77`, `PHA` ... `LDA CRuntime.FPL`, `STA 0x77` after its
  frame is made, the old value back before it returns), so the inner routine reaches them through
  `ZP.IDY` loaded from there, however deep the calls between them, recursion too.
- **`case`** works its selector out once (into a hidden variable unless it is a global), then
  compares it with each arm's labels in turn: an arm of one value is a compare and a branch past
  its statement; a list or a range goes to the statement on a match.
- **Operands where they are.** A constant, a global and a frame variable are not loaded until an
  operation needs them: `k + prime` is `LDA k, ADC prime` straight from zero page. A value is
  worked on in `ZP.TOP`; an operation the runtime does (`* div mod` on integers and longints,
  every real operation) has its left side in `ZP.NEXT`. A left side already in a register goes on
  the 6502 stack only when the right side's code would change that register.
- **The last operation of an assignment** to a zero page variable of its type stores straight
  into it (`k := k + prime` is `CLC`, `LDA k`, `ADC prime`, `STA k` ...), and `x := x + 1` or
  `x - 1` on an integer is `INC` (`DEC`).
- **Conditions are branches.** A relation sets the flags and one branch goes on them (signed
  integers use `SBC` and the overflow flag; chars and booleans compare unsigned). `and`, `or` and
  `not` in a condition branch on each side in turn, left to right (short-circuit, as Turbo Pascal 4's
  default); as a value a condition is 1 or 0 in `ZP.TOP0`.
- **`for`** works its limit out once (a constant stays one). With a constant limit (not the
  type's last value) the variable steps first and the loop goes back while it is not the limit
  plus one: a compare of the low byte and one branch in most passes; after the loop the variable
  is the limit, as Turbo Pascal leaves it. With another limit the variable is compared with it
  before it steps, so it never steps past it (a loop to `MAXINT` ends). The first test is left out
  when the start and the limit are constants that meet it. That is for a global integer, char,
  boolean or enumeration in zero page. Any other (a routine's own, a global in the data area) is
  `v := a`, the limit into a slot; to the end unless `v <= b` (`>=`); the statement; to the end
  if `v = b`; `v := v + 1` (`- 1`); back.
- **Pointer loops** (`Loops.asm`). pas reads a loop ahead and, where it may, keeps a pointer to
  `a[v]` (a global array of bytes, `v` a global integer) in zero page, so the element is `[p]`
  and costs no addition:

  | The loop | When | Then |
  |---|---|---|
  | `for v := ... do S` | `S` uses `a[v]`, assigns no `v` and calls no routine | `p = a + v` before the loop, and `p` steps with `v` |
  | `while v < b do S`, `v <= b` | `S` uses `v` only as `a[v]` and in `v := v + s` or `v - s` (`b` and `s` constants or globals `S` does not assign), and calls no routine | `p` stands for `v`: the test is `p` against `a + b` (worked out before the loop), a step moves `p`, the loop is tested at its bottom (high bytes first: 9 cycles while they differ), and `v = p - a` after it |

  A `for ... to` a constant (not `MAXINT`) is a **Y loop** when nothing in `S` uses `Y`: only zero
  page integers, chars and booleans, constants, arrays of bytes and the operators other than
  `* / div mod shl shr`; no routine or builtin, frame, string or record, `for` or `case`. Before
  it `e = a + limit + 1` is worked out (its high byte kept) and the base moves so that its page
  ends at `e`: `p`'s low byte becomes `e`'s, and `p`'s high byte and `Y` hold the rest, so `a[v]` is
  `[p], Y`. The step is `INY` and a branch back while `Y` does not wrap to 0, then the page:
  5 cycles a step, as cc's Y loops ([CC.md](../../C/Docs/CC.md#pointer-loops)). `v` steps beside
  it only if `S` reads it; after the loop it is the limit, as always.

  In the sieve the two `for` loops over `FLAGS` are Y loops and the `while` a pointer loop.
- A multiply by a power of two (2 to 32768) is shifts, as `shl` is; constants are worked out when
  compiling. `shl` and
  `shr` by a constant are shifts of `TOP` (by 8 or more a byte move first); by a variable,
  `PRuntime.Shl` and `Shr`.
- **Ctrl+C** (or the NMI button) stops the program wherever it is, and its loops carry no check:
  `Hopper()` first keeps the stack pointer (`PRuntime.BreakSP`) and makes `PRuntime.Break` the
  BIOS's break handler (`Address.BreakVector`, [API.md](../../../Docs/API.md#break-handler)), 15
  bytes in all. On a break the BIOS sends the program there (after the BIOS call it is in, if
  any); `PRuntime.Break` puts the stack back and returns from `Hopper()` with the break flag
  still set, so the shell drops the chained lines up to a `!` line (turbo's way back), as after
  any program. A program waiting for a key gets Ctrl+C as the key instead.

## Records

A record type's fields are entries after its own in the names' table, hidden from other names,
each with its record's entry as its owner (`Symbols.FindField` looks them up after a `.`; a
nested record's fields are among them, with their own owner). A record variable is its fields
one after another.

The first pas's arrays and records (a global array of scalars or of flat records, a flat record:
fields of integer, longint, real, boolean, char and enumerations only) keep their own code, as
in the benchmarks: the variable's address in zero page, `r.f` puts it in `ZP.IDY` and adds the
field's offset, then reads or writes through `[ZP.IDYL]` (`[ZP.IDYL], Y` for a wider field); an
array of records is an array whose elements are that size (an index is scaled by shifts for a
power of two, else by `CMath.Mul16`). `r := s` copies the record (`PRuntime.Move`).

## Any type: Types and Desig

A type is a byte: the number of an 8-byte entry in a table (`Types`, 2 KB of the heap): its kind,
size, an array's low bound, count and element type, a record's entry among the names, a
pointer's type name's entry (so `^T` may come before `T`). Entries 1-8 are the first pas's types
(integer ... record), so a scalar's type is what it was, and a pointer is a scalar of 2 bytes.

`Desig` reads a designator (a variable, then `.f`, `[i, j]`, `^` in any order) for the variables
the first pas does not work on: those whose type is not one of its kinds, a routine's arrays and
records, a pointer followed by `^`, and a first pas's array or record whole. A routine's array or
record that its frame (256 bytes) has no room for is in the data area instead, as Turbo Pascal 3
puts every local by default (`{$A+}`): a routine that calls itself shares it. Where it is so far
is a fixed address (the data area, zero page), a frame offset, or `ZP.IDY` and an offset; code
is written only for what is not known when compiling: a pointer's value (into `ZP.IDY`), an
index that is not a constant (times the element's size by shifts and added to the address; a
size under 256 that is not a power of two by `PRuntime.ElemAt`, the address in `X`, `Y`: 9 bytes
where `CMath.Mul16` and the addition took 24, and a little faster; 256 and over by
`CMath.Mul16`). A constant index and a field are only an offset. The end is a scalar's operand (`LDA
0xD994`, `[CRuntime.FP], Y`, `[ZP.IDYL], Y`), an address (a `var` argument), or a whole array or
record, copied with `PRuntime.Move` (or `MoveN` past 255 bytes); an array or record by value is
copied into the callee's frame the same way.

Inside `with`, `Symbols.Find` looks a name up among the with records' fields first (Desig's
table of them, innermost last) and says `sWithField`; Desig starts such a designator at the
record: its fixed address or frame offset, or `ZP.IDY` loaded from where its address was kept.

`New` takes a block of the BIOS heap 2 bytes longer than the variable: the first 2 link it to the
block `New` took before it (`PRuntime.heapList`, the newest first), so `Release` gives back the
blocks up to the one `Mark` saw, and `Dispose` takes its block out of the list.

## Strings

A string variable is its length, then its characters, with its n (`string[n]`) in the byte
before it, so a store knows how much fits: a global's `n + 2` bytes come from the heap when the
program starts (as an array's), and its address is in zero page; a typed constant is
`const byte[] gNAME = { n, length, characters ... }`. A string expression is worked out in
`PStr.Sb` (256 bytes: its length, then up to 255 characters): `s := t + 'x'` is `PStr.Load`
(t), `PStr.AppendLit`, `PStr.Store` (s). A left side that is already in `Sb` waits in `PStr.Sb2`
while the right side is worked out there. A literal is a C string (in a `const string sNNNN`), so it
cannot hold `#0`. A comparison leaves the flags as `CMP` does (Z equal, C the left after or
equal), and a char compared with a string is a string of one character.

A routine's strings are blocks of the heap of their own for each call: the frame holds the string's
address, as it does a `var` parameter's, so both are read and written by the same code. The
routine takes its variables' (and a function its result's) when it starts (`PLocal.New`), the caller
makes a value parameter's (`PLocal.Value`, from `Sb`), and the routine gives them all back at its end,
`Exit` or not (`PLocal.Free`; a function's result goes to `Sb` first, `PLocal.Result`). A string
variable costs a call about 1,000 cycles (65 microseconds), a value parameter of 10 characters about 1,700; a
`var` parameter costs no string. When the heap is full the program says `out of memory` and stops.
A `goto` out of a routine does not give its strings back.

`Sb2` holds one left side. When another has to wait (`a + (b + (c + d))`, or a function that works on
strings called on the right), `PStr.Push` keeps the one there in the heap (`PRuntime.Spill`), and it is
back in `Sb2` once the newer one is used (`PRuntime.Unspill`).

## Sets

A set of values 0 to hi is `hi div 8 + 1` bytes, a bit each (`set of Sym` of 8 names is a byte,
`set of char` 32). A set expression is worked out in `PSet.Sa` (32 bytes): a variable is loaded
into it (`PSet.Load`, the rest 0), a constructor is `Clear` then `Add` or `AddRange` for each
element, and a left side waits on PSet's stack while the right side is worked out (`Push`, then
`Union` ...). `x in s` is `x` in `TOP`, `s` in `Sa`, `PSet.In` and a branch on the carry.

## Files

The BIOS has one file open at a time, and a program may load overlays while its files are open,
so `PFile` never keeps one open: `Reset` loads the file whole into the heap (`FileSize`,
`FileLoad`), and `Rewrite` gathers what is written in a buffer in the heap (256 bytes, doubled
when full) that `Close` saves (`FileStartSave` ...). A `text` variable is 48 bytes: the buffer,
its length, where reading is, its size, the mode and the name. A line ends with LF (CR LF is
read as one); `Read(c)` at the end of a line gives a space. A file that cannot be read or written
stops the program (`cannot open name`).

## The runtime

pas's programs use the C runtime's units (`/usr/include/c`, [CC.md](../../C/Docs/CC.md#the-runtime)):
`CZP` always, and `CRuntime` (frames), `CMath` (`* div mod` on integers), `CMath32` (on longints), `CPrint` (writing) and `CFloat`
(reals, with `System/Float.asm`) when they need them. The Pascal runtime (`Applets/Pascal/Runtime`,
`/usr/include/pas` on the board) adds:

| Unit | Has | A program uses it if |
|---|---|---|
| `PRuntime` | Widening an integer to a longint, the clock (`Millis`), keys (`KeyPressed`, `ReadKey`), the command line (`ParamCount`, `ParamPtr`), comparing arrays of char (`CompareN`), writing in a field (`WriteInt`, `WriteLong`, `WriteBool`, `Spaces`, `PadOne`; `PushTop`, `PullTop` keep a value while its width is worked out), `AbsInt`, `AbsLong`, `Shl`, `Shr`, an element's address when its size is not a power of two (`ElemAt`), an array's memory (`Alloc`), typed constants' values (`Init`), the data area (`Claim`), a copy (`Move`, `MoveN`), `New`, `Dispose`, `Mark`, `Release`, `PStr`'s left sides that wait (`Spill`, `Unspill`), a block or the end of the program (`Take`), the way out on Ctrl+C (`Break`) | Always |
| `PReal` | A longint in `TOP` to a real (keeping `NEXT`), `Write(r:w:d)` (`Float.Print` with the field's spaces first), `Random`'s fraction | It has a real |
| `PRead` | `Read` of a real (`ReadReal`) | It reads a real |
| `PScale` | Digits and a power of ten made a real (`Make`), as pas itself makes a constant | It has `PRead` or `PNum` |
| `PMath` | `Round`, `Int`, `Frac`, `Sqrt` | It calls one of them |
| `PNum` | `Str` and `Val` of a real, and a real written to a file | It does one of them |
| `PSet` | Sets: `Sa` (32 bytes) and a stack of 4 for left sides, `Clear`, `Add`, `AddRange`, `Load`, `Store`, `Push`, `Union`, `Diff`, `Inter`, `In`, `Equal`, `Sub`, `Sup` | It has a set |
| `PFile` | Text files and the console's input: `IoCheck` and `IOResult` ({$I-}), `Assign`, `Reset`, `Rewrite`, `Close`, `To`, `Char`, `Text`, `Chars`, `Int`, `BoolText` ..., `From`, `ReadChar`, `ReadInt`, `ReadLong`, `ReadStr`, `ReadLn`, `Eof`, `Eoln`, `Erase`, `Rename` | It has a file, `Read`, or writes an array of char |
| `PStr` | Strings: `Sb` and `Sb2`, `Load`, `Lit`, `LoadChar`, `Append` ..., `Store`, `Compare` ..., `Write`, `Copy`, `Pos` ... | It has a string variable or a string operation |
| `PLocal` | A routine's strings: `New`, `Value`, `Free`, `Result` | A routine has a string variable, value parameter or result |
| `PEdit` | `Insert`, `Delete`, `Str`, `Val` | It calls one of them |
| `PSys` | `Randomize`, `Random` (16-bit xorshift), `Fill`, `MoveBytes`, `UpCase`, `Delay`, `ClrScr`, `ClrEol`, `GotoXY` | It calls one of them |
| `PFrame` | Under `{$S+}`: a word in a frame or through `IDY` (`FrameTop`, `TopFrame`, `FrameIdy`, `IdyTop`, `TopIdy`), `IDY += A` (`AddIdy`), a frame made and dropped (`Enter`, `Leave`) | It has small code that needs them |
| `POvl` | Overlays: the areas (`Start`), a call (`Call`), a goto out of them (`Unwind`) | It has an overlay |

`PRuntime` uses no unit (its `ZP` names are `CZP`'s) and zero page `0x66`-`0x6C`; `PReal` uses
`PRuntime`, `System/Float` and `0x6D`; `PScale` uses no unit and `M0`-`M12`; `PStr` uses `PRuntime` and `M0`-`M7` (no `Float` call is under
way while a string is worked on); `PSet` uses no unit and `M0`-`M1`; `PFile` uses no unit and
`0x6E`-`0x6F`; `PFrame` uses no unit and only `CRuntime`'s `FP` (`0x5A`-`0x5B`). `PStr` and `PEdit` are kept under 10,000 bytes, so Install /usr
gives them no pre-built image.

## How it works

The BIOS has one file open at a time, so pas loads the whole source into the heap first (with a 0
after it), then opens the `.asm` and writes it as it compiles, through cc's `AsmOut`
(`Applets/C/AsmOut.asm`: a 256-byte buffer and its peephole window). The units:

| Unit | Does |
|---|---|
| `Scanner` | The tokens. `Mark` and `Back` look ahead and come back, which the parser uses to see whether an operand is simple, whether an `or` comes in a condition, and whether a bracket holds a condition or a value |
| `Symbols` | The names: 20-byte entries known by a 16-bit number, each with its name in a pool at the table's other end, searched newest first; the standard names are the first entries. `Push` and `Pop` keep an entry while an expression is read; a routine's locals go at its end (`Cut`) |
| `Gen` | The operands (a descriptor of 6 bytes: kind, type, value) and `Fmt`, which writes a template (`"LDA %a|ADC %b|STA ZP.TOP%k|"`) for each byte of them; the strings' pool |
| `Expr` | Expressions, calls, builtins, comparisons and conditions |
| `Parse` | The program, declarations, routines and statements, `Write` and `WriteLn` |
| `Loops` | Pointer loops: reads a loop ahead, and keeps the pointers of the loops being compiled |
| `Types` | The types' table |
| `Desig` | Designators of any type: `.f`, `[i]`, `^`; `with`; `New`, `Dispose`, `Mark`, `Release` |
| `More` | The builtins `pas.004` has, as statements and as functions |
| `Fail` | The errors ("line N: message"), the names' and strings' buffers |

pas is in five parts, built together by the IDE from `pas.asm` and `pas.001.asm` to `pas.004.asm`:

| File | Holds | Bytes |
|---|---|---:|
| `pas` | `pas.asm`, `Fail`, `Scanner`, `Symbols`, `Types`, `Gen`, `Expr`, `Desig`, `AsmOut`, the small parts of `Parse` they call, and every unit's changing data; packed (`SMALLCODE`, [Assembler.md](../../../Docs/Assembler.md#small-code)) | 22,431 |
| `pas.001` | The declarations: `Parse.Program` and the rest of `Parse`'s declaration part; the end, `Start.Finish` (the output closed, the chain to asm, what an earlier compile left deleted); `Deferred` | 8,905 |
| `pas.002` | The statements: `Parse.Compound`, the rest of `Parse`'s statement part, `Loops`; `Parse.Run` (its second entry) | 9,409 |
| `pas.003` | The start, run once: `Start.Begin` (the arguments, the source and its includes, the tables and the standard names, the output opened) | 2,501 |
| `pas.004` | The builtins used seldom: `More.Statement` (every builtin statement but `Write`, `Mem`, `Exit` and `Break`: the files', `New`, `Halt`, `Insert` ...) and `More.Function` (`Hi` to `SizeOf`, and `Expr.Seldom`: `ParamStr`, `KeyPressed`, `Millis`, `ReadAt` ...), through pas's stubs `Expr.MoreStatement` and `MoreFunction`; a constant made a real (`More.RealConst`, through `Gen.RealConst`) | 4,565 |

The overlays take turns in one area after `pas` (`System/Overlay`, [Assembler.md](../../../Docs/Assembler.md#overlays-built-on-their-own-exports-and-at-ide-only)),
loaded from beside `pas` as typed or from `/bin`. pas's `Hopper()` calls `pas.003` (`Begin`), then
`pas.001` (`ParseProgram`, then `Finish`); the declarations call `pas.002` (through pas's stub
`Compound`) for the statements of each routine and of the program, so each routine loads both
`pas.001` and `pas.002` once more (about 170K cycles a load). A builtin of `pas.004`, or a real constant, loads it and
then `pas.002` again: about 0.4M cycles (27 ms) each. `Overlay.Done` after `Begin` says
`pas.003` is not wanted back. `pas.asm`'s `Keep()`, never run, names what the overlays call and
the data they change, so that `pas` has them: changing data that `Keep()` misses is in each overlay
that names it, and lost when another is loaded. An overlay is loaded while the `.asm` is being
written: that needs BIOS 1.10 (a `FileLoad` keeps a save in progress, [API.md](../../../Docs/API.md)).

pas takes 31,939 bytes (0x0B00-0x87C3, its overlays' area included); the source (or the largest of it and its includes), its tables (2 KB of types, a 1,792-byte string pool, AsmOut's buffers)
and the names are in the heap. The names take what is left: each is 21 bytes and its letters, so
about 400 short names fit beside a 6 KB source (P4 has about 550). A pointer loop is only made for
arrays among the first 256 names. Its zero page: `0x59`-`0x5E`, `0x62`-`0x85` (AsmOut `0x60`-`0x61`,
`0x86`-`0x8E`), `0x8F`, `0x90`-`0xAF`, `0xB0`-`0xDE`.

## Long methods

asm reads a method's body whole, so a very long one can be too much for it. Once a method has
written 288 lines, pas puts further statements off: in a `begin ... end` a run of them (up to about
256 lines), elsewhere one statement (a case's arm, an `if`'s branch); at a `case`'s arm, the rest of
its arms (and its `else`) go together, as a case of them on the same selector in a method of their
own. It first compiles them with
nothing written (`Parse.deferTry`, `Gen.mute`), to see that they hold no `goto`, label, `Exit` or
`Break` (a run ends before a statement that has), are not in a `with` or a pointer loop, and come
to 8 lines or more; then it writes a call,
`dLNNNN();`, and keeps their place in the source (`Scanner.SaveMark`) above the string pool's
strings (`Gen.qLow`). After the routine's `}`, `Parse.Deferred` (in `pas.001`) writes each as a
method of its own, `dLNNNN()`, compiling them again from their place (`Scanner.BackTo`, through
`pas.002`'s second entry `Run`: two overlay loads each); their own statements may be put off in
turn. A frame's variables are reached through `CRuntime.FP`, which a call keeps, so the routine's
locals are the same there. A method under 288 lines is written as before.

## Include files: {$I name}

`{$I name}` (Turbo Pascal 3's) reads the file `name` where it stands, in the folder pas was
started in: declarations, routines or statements. pas holds one file at a time:

| Step | What happens |
|---|---|
| Before the compile | pas looks through the source for `{$I name}` and makes one buffer as big as the largest file (the source or an include). No include: the source stays as it was loaded. |
| At `{$I name}` | The include is loaded over the source (FileLoad, during the `.asm` save: BIOS 1.10). |
| At its end | The source is loaded again, and pas goes on after the `{$I name}`. |

So a big program fits when each file does: giblp (42 KB) is a 4.7 KB source and eight includes of
2-6 KB. An error in an include is `name line N: message` (turbo shows it, but cannot open the
editor there). An include in an include is `not taken yet`. A statement may run on from one include into the
next: where pas looks ahead and comes back over an include's end, it loads the include again
(its `{$I name}` read again from the source, `Scanner.Back`). Without an include, pas writes the same
code as before; looking for one costs about 0.1% of a compile (20-40K cycles).

## Overlays

`overlay` before a procedure or function of the program (Turbo Pascal 3's) keeps its code in a file
beside the program, `name.001`, `name.002` ..., loaded when it is called:

```pascal
overlay procedure Load;  begin ... end;     { these two take turns in one area ... }
overlay procedure Save;  begin ... end;
var n : integer;                            { any other declaration ends the group }
overlay procedure Help;  begin ... end;     { ... and this one has another }
```

| | |
|---|---|
| Memory | One area a group, as big as its largest overlay, between the program and the heap |
| Calls | Any, recursion too. A call between two overlays of a group loads the called one, then the caller again when it returns |
| Routines inside | They are in the overlay with it. `overlay` on a routine inside another is read and not used |
| `forward` | `overlay ... forward` is `not taken yet`; an ordinary `forward` heading may have its body as an overlay |
| Limits | 61 overlays, 15 groups (`too many names or too much data`) |
| A missing file | `overlay not found: name.002`, exit status 2. Looked for beside the program as it was typed, then in `/bin` |

A call costs about 150 cycles more when the overlay is there, and a load about 61K cycles and 15.5 a
byte (4.9 ms for 757 bytes, 11.4 ms for 6,889). Turbo Pascal 3 has one file a group; a file each
loads faster above about 1 KB (`FileLoad` against `FileReadAt`). Variables, parameters and typed constants
are never in an overlay, so nothing they hold is lost when it goes.

pas writes a routine's method (and its strings and inner routines) as `opNAME()` between
`overlay N;` and `overlay 0;` ([Assembler.md](../../../Docs/Assembler.md#overlays-overlay-n)), and `pNAME()` as the stub
that `POvl.Call` reads: `JSR POvl.Call  JMP opNAME  BIT 0xGGNN` (group GG, overlay NN). `Hopper()`
first has `POvl.Start` take the areas, up to `oEND`. A `goto` to the program's statements clears what `POvl` has as
running (`POvl.Unwind`). Before asm runs, pas deletes the program and the overlays an earlier compile
left, so that a program never loads another compile's.

Overlays save memory when the program runs, not when it is compiled: pas's names and asm's arena
hold them all. giblp ([GIBL.md](../../GIBL/Docs/GIBL.md#giblp-gibl-in-pascal)) has ten overlays in one
group, 4,129 bytes in all: with their area it takes 29,513 bytes of memory, for 32,147 in one
piece, and its programs run at the same speed, since none is called while one runs.

What an overlay saves is its size less 9 bytes for its stub, and only the largest of a group takes
memory: so the most is saved by one group, the overlays side by side in the source, of routines
that do not call each other in a loop. A routine of a few dozen bytes is not worth one.

## Small code: {$S+}

`{$S+}` makes pas call `PFrame` where it would write the same few instructions again and again:
a word loaded from or stored in a frame (`LDY #n` and a 3-byte call where there were 9 bytes), a
pointer loaded from a frame, a word through `IDY`, `IDY` plus a constant, and a frame made and
dropped. `{$S-}` (the default) writes them in place. It is for programs too big for memory, such
as those in overlays; a program with no frames and no words through pointers is the same either
way. Each call costs 12 cycles, so recursion is slower.

| Program | Code | With `{$S+}` | Cycles | With `{$S+}` |
|---|---:|---:|---:|---:|
| `fibo.pas` | 418 | 369 | 802,317 | 1,147,085 (+43%) |
| `sieve.pas`, `mandel.pas`, `nrl.pas`, `crunch.pas` | | the same | | the same |
| `struct.pas` (tests) | 3,388 | 3,047 | 287,695 | 283,165 |
| `records.pas` | 4,251 | 3,896 | 304,397 | 296,342 |
| `nested.pas` | 3,102 | 2,527 | 303,562 | 298,179 |
| `varcase.pas` | 1,885 | 1,501 | 200,552 | 192,472 |

Over the 12 programs in `tests/TestData/Pascal` the code is about 9% smaller (1% to 20%).
`PasTests.SmallCode` checks that `struct.pas` prints the same with it, in less code.

## Speed

The benchmarks, Ken's listings unchanged, against assembly and C
([Benchmarks/README.md](../../../Benchmarks/README.md#pascal)):

| Benchmark | Pascal | Assembly | C |
|---|---:|---:|---:|
| BYTE sieve | 0.77 s | 0.72 s | 0.67 s |
| Fibo | 0.05 s | 0.01 s | |
| Mandelbrot | 2.52 s | 2.93 s | 2.45 s |
| NRL (longint) | 0.09 s | 0.10 s | |
| Interface Age | 1.85 s | 1.90 s | 1.74 s |

Compiling (pas alone, from Enter to `Wrote`, asm not counted; 14.7456 MHz):

| Source | Cycles | Time | Where the time goes |
|---|---:|---:|---|
| 13 test programs, `alpha.pas` to `varcase.pas` | 121.4M | 8.2 s | Loading the overlays, the BIOS (files), AsmOut |
| giblp (42 KB, 200 routines, 9 files) | 156.5M | 10.6 s | Loading the overlays, finding names |

A keyword is looked up among those with its first letter (`kwStart`, `kwToken`), a name from
the newest entry back with a pointer that steps 20 bytes, and a name is read in one loop; a template's
characters between its `|` and `%` codes go into AsmOut's window at once (`AsmOut.Run`), and a
line's text from there into the output buffer through one index.
Each routine loads `pas.001` and `pas.002` again (about 15 KB): the largest cost left. Copies kept in
the heap would not help: beside the names there is room for one at most, and only in small programs.

## Open issues

### Gaps against Turbo Pascal 3

What Turbo Pascal 3 has and pas does not, most worth closing first (value for the cost). **P4**
marks what Wirth's Pascal-P4 compiler (`pcom.pas`, 4,119 lines) and its interpreter (`pint.pas`)
need: P4 is the planned overlay showcase.

| # | Gap | Value | Cost | P4 |
|---:|---|---|---|---|
| 6 | Arrays of strings, strings in records | medium | medium | no |
| 15 | `Sin`, `Cos`, `ArcTan`, `Exp`, `Ln`; `Write(r)` in E notation | medium | medium | no |
| 23 | `byte`, type casts, `absolute`, `var` parameters without a type, `^G` characters, `GetMem`, `MemAvail` | medium | medium | no |
| 24 | Typed constants of records, sets and pointers | low | small | no |
| 19 | Range checks (`{$R+}`) and run-time errors that name the line (turbo's Find run-time error) | medium | medium | no |
| 20 | Big programs: the names fill what the heap has left (about 400 short ones beside a 6 KB source; P4 has 554), the largest file (the source or an include) in the heap, and asm's arena (about 36K; asm's big mode reads each method's body back from the card, so a program as big as a BIOS file assembles) | high | large | yes |
| 22 | turbo: no Options menu (compile to memory), Find run-time error, eXecute or error column | low | medium | no |

### Code

- An error in the program's own file after an `{$I name}` can be given the wrong line (prun.pas:
  `line 36` for an error on line 66).
- Pointer loops take arrays of bytes only, and one array a loop; outside them each `a[i]` adds
  `i` to the array's address. A `while` pointer loop works `e = a + b` and `p = a + v` out each
  time it starts (the sieve's inner loop starts 18,990 times), and `v = p - a` after it even when
  nothing reads `v`.
- A call moves `FP` twice and loads its parameters through `[FP], Y`, and a function's result
  goes through its frame: Fibo is 6.6 times assembly.
- A multiply by a constant that is not a power of two calls `CMath.Mul16` (cc makes it shifts
  and adds); Mandelbrot is 1.04 times C.
- A `for` over a variable other than a global in zero page is not the fast loop: each pass
  compares and steps it as an assignment does.
- `Write(r)` without `:w:d` writes 6 decimals rather than Turbo
  Pascal's E notation.
- Real constants are worked out one at a time by the program: `1.5 * 2` is a multiply when it runs, and cannot be a `const`.
  Each costs pas about 27 ms (`pas.004` loaded).
- Labels are numbered across the program in 2 bytes; asm takes at most 255 labels and 255
  branches in a method (a long method is split, [Long methods](#long-methods), which helps).
- A `case` is a chain of compares, about 8 lines a label.
- `shr` of a negative constant is worked out wrongly when compiling: `-1024 shr 9` gives -2
  (Turbo Pascal: 126). Of a variable it is right.
- There is no range checking (`{$R+}`) and no check of a division by zero.

Tests: `tests/Hopper6502.Bios.Tests/PasTests.cs` (the benchmarks, `tests/TestData/Pascal/features.pas`,
errors, `pas -r`).
