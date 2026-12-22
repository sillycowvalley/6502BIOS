{ giblp6.inc: part of giblp.pas (giblp.pas has the notes) }

{ MUL: the magnitudes multiplied, unsigned (VALU past 16 bits), then the sign.
  The product is kept on the stack as it grows, as his code does, so VALU
  leaves the low 16 bits there. }
procedure MUL;
var b, c, p, q, sgn : integer;
begin
  fixSigns;
  b := rd(arith + ap - 4);
  c := rd(arith + ap - 2);
  sgn := -32767 - 1;
  p := 0;
  wr(arith + ap - 4, 0);
  while c <> 0 do
  begin
    if (c and 1) <> 0 then
    begin
      q := p + b;
      wr(arith + ap - 4, q);
      if (q xor sgn) < (p xor sgn) then      { a carry out of 16 bits }
      begin
        progErr(eVALU);
        Exit
      end;
      p := q
    end;
    c := (c shr 1) and 32767;
    b := b shl 1;
    if b = 0 then Break
  end;
  ap := ap - 2;
  if (num and 1) <> 0 then
    flipSign(arith + ap - 2)
end;

{ NEXT v, after the checks: v + step, then v and the limit on the stack for
  GTR (both inverted for a negative step). In parts, so that each is a small
  method for asm. }
procedure nextPush(f, y : integer);
var k : integer;
begin
  ram[arith + ap] := ram[vL + y];
  ram[arith + ap + 1] := ram[vH + y];
  ram[arith + ap + 2] := ram[f + 1];
  ram[arith + ap + 3] := ram[f + 2];
  ap := ap + 4;
  if (Ord(ram[f + 4]) and 128) <> 0 then
    for k := 1 to 4 do
      ram[arith + ap - k] := Chr(255 - Ord(ram[arith + ap - k]))
end;

procedure nextStep(f, y : integer);
begin
  regB := Ord(ram[vL + y]) + Ord(ram[vH + y]) shl 8
    + Ord(ram[f + 3]) + Ord(ram[f + 4]) shl 8;
  ram[vL + y] := Chr(regB and 255);
  ram[vH + y] := Chr(hi(regB));
  nextPush(f, y)
end;

procedure nextV;
var f, y : integer;
begin
  if forPtr = 0 then
  begin
    progErr(eNEXT);
    Exit
  end;
  f := ws + wsFor + forPtr - 7;
  y := Ord(ram[arith + ap - 1]);
  if y <> Ord(ram[f]) then
  begin
    progErr(eFOR);
    Exit
  end;
  ap := ap - 1;
  nextStep(f, y)
end;

{ CALL: Pascal cannot run machine code }
procedure callML;
begin
  progErr(eSTMT)
end;

{ testNum: a number onto the stack (VALU if it grows past 15 bits, as he
  checks it) }
procedure testNum;
var r, orig, c : integer;
begin
  skipSpaces;
  c := Ord(ram[cursor]);
  if (c < 48) or (c > 57) then
  begin
    testFail;
    Exit
  end;
  r := 0;
  while true do
  begin
    orig := r;
    r := r * 2;
    if r < 0 then Break;
    r := r * 2;
    if r < 0 then Break;
    r := r + orig;
    if r < 0 then Break;
    r := r * 2;
    if r < 0 then Break;
    if (r and 255) + (c and 15) > 255 then
    begin
      r := r + (c and 15);
      if r < 0 then Break
    end
    else
      r := r + (c and 15);
    cursor := cursor + 1;
    c := Ord(ram[cursor]);
    if (c < 48) or (c > 57) then
    begin
      push(r);
      pc := pc + 2;
      Exit
    end
  end;
  progErr(eVALU)
end;

{ pDec: regA in decimal, padded to @ + 1 characters (his width) }
procedure pDec;
var u, q, n, k, d : integer;
begin
  u := regA;
  if regA < 0 then
  begin
    u := -u;
    putChar(45)
  end;
  num := Ord(ram[vL]) and 127;
  d := ws + wsDigits;
  n := 0;
  repeat
    q := ((u shr 1) and 32767) div 5;       { u div 10, u unsigned }
    ram[d + n] := Chr(48 + (u - q * 10));
    n := n + 1;
    num := num - 1;
    u := q
  until u = 0;
  while num >= 0 do
  begin
    ram[d + n] := ' ';
    n := n + 1;
    num := num - 1
  end;
  for k := n - 1 downto 0 do
    putChar(Ord(ram[d + k]))
end;

{$S+}
{ port: after ESC, the rest of an escape sequence (an arrow key, Delete):
  ESC [ ... final or ESC O final, the final character 64 or above. Left out,
  as int does. }
procedure skipEscape;
var c : integer;
begin
  c := getChar;
  if (c = 91) or (c = 79) then
    repeat
      c := getChar
    until c >= 64
end;

{ port: the line at lineInput in upper case, as int takes it, but for text in
  quotes and the file name after LD, SV or CH (names keep their case). mode: 0
  folding, 1 in quotes, 2 in a file name (to a colon). }
procedure foldLine;
var y, c, mode, w : integer;
begin
  mode := 0;
  y := lineInput;
  c := Ord(ram[y]);
  while c <> 13 do
  begin
    if mode = 1 then
    begin
      if c = 34 then mode := 0
    end
    else if mode = 2 then
    begin
      if c = 58 then mode := 0
    end
    else if c = 34 then
      mode := 1
    else if (c >= 97) and (c <= 122) then
      ram[y] := Chr(c - 32)
    else if (c = 32) and (y >= lineInput + 2) then
    begin
      w := Ord(ram[y - 3]);
      if (y = lineInput + 2) or (w < 65) or (w > 90) then
      begin
        w := Ord(ram[y - 2]) * 256 + Ord(ram[y - 1]);
        if (w = 19524) or (w = 21334) or (w = 17224) then
          mode := 2
      end
    end;
    y := y + 1;
    c := Ord(ram[y])
  end
end;

{ the next line of a file being typed in; 0 at its end (then RUN, or the
  keyboard) }
function feedLine;
var n, c : integer;
begin
  n := 0;
  feedLine := 1;
  while true do
  begin
    if feedPtr >= memEnd then
    begin
      if n <> 0 then Break;
      feeding := 0;
      feedLine := 0;
      if feedRun = 0 then Exit;
      feedRun := 0;
      if feedExit <> 0 then
        feedExit := 2;
      ram[lineInput] := 'R';
      ram[lineInput + 1] := 'U';
      ram[lineInput + 2] := 'N';
      ram[lineInput + 3] := Chr(13);
      feedLine := 1;
      Exit
    end;
    c := Ord(ram[feedPtr]);
    feedPtr := feedPtr + 1;
    if c = 10 then Break;
    if c = 13 then
    begin
      if feedPtr < memEnd then
        if Ord(ram[feedPtr]) = 10 then
          feedPtr := feedPtr + 1;
      Break
    end;
    if (c >= 32) and (c < 127) and (n <> maxLen - 1) then
    begin
      ram[lineInput + n] := Chr(c);
      n := n + 1
    end
  end;
  ram[lineInput + n] := Chr(13)
end;
{$S-}
