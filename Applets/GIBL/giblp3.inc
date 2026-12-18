{ giblp3.inc: part of giblp.pas (giblp.pas has the notes) }

procedure pushResult;
begin
    ram[arith + (ap - 4)] := Chr(r);
    ram[arith + (ap - 3)] := Chr(0);
    ap := ap - 2;
    ilReturn
end;

function testEq;
begin
    if (Ord(ram[arith + (ap - 4)]) <> Ord(ram[arith + (ap - 2)])) then
    begin
      testEq := 0;
      Exit;
    end;
    testEq := Ord((Ord(ram[arith + (ap - 3)]) = Ord(ram[arith + (ap - 1)])))
end;

function multiCmp;
var f : integer;
begin
    regA := (rd(((arith + ap) - 4)) - rd(((arith + ap) - 2)));
    f := 0;
    if (regA = 0) then
      f := 1;
    if ((hi(regA) and 128) <> 0) then
      f := (f or 2);
    num := f;
    multiCmp := f
end;

procedure NEQ;
begin
    pushResult((1 - testEq))
end;

procedure EQ;
begin
    pushResult(testEq)
end;

procedure LSS;
begin
    pushResult(Ord((((multiCmp and 3)) = 2)))
end;

procedure LEQ;
begin
    pushResult(Ord((((multiCmp and 3)) <> 0)))
end;

procedure GTR;
begin
    pushResult(Ord((((multiCmp and 3)) = 0)))
end;

procedure GEQ;
begin
    pushResult(Ord((((multiCmp and 2)) = 0)))
end;

procedure andOP;
begin
    ram[arith + (ap - 4)] := Chr((Ord(ram[arith + (ap - 2)]) and Ord(ram[arith + (ap - 4)])));
    ram[arith + (ap - 2)] := Chr((Ord(ram[arith + (ap - 1)]) and Ord(ram[arith + (ap - 2)])));
    ap := ap - 2
end;

procedure orOP;
begin
    ram[arith + (ap - 4)] := Chr((Ord(ram[arith + (ap - 2)]) or Ord(ram[arith + (ap - 4)])));
    ram[arith + (ap - 2)] := Chr((Ord(ram[arith + (ap - 1)]) or Ord(ram[arith + (ap - 2)])));
    ap := ap - 2
end;

procedure eorOP;
begin
    ram[arith + (ap - 4)] := Chr((Ord(ram[arith + (ap - 2)]) xor Ord(ram[arith + (ap - 4)])));
    ram[arith + (ap - 2)] := Chr((Ord(ram[arith + (ap - 1)]) xor Ord(ram[arith + (ap - 2)])));
    ap := ap - 2
end;

procedure notOP;
begin
    if (((Ord(ram[arith + (ap - 2)]) or Ord(ram[arith + (ap - 1)]))) = 0) then
      ram[arith + (ap - 2)] := Chr(1)
    else
    begin
      ram[arith + (ap - 2)] := Chr(0);
      ram[arith + (ap - 1)] := Chr(0);
    end
end;

procedure putString;
var c : integer;
begin
    while true do
    begin
      c := Ord(ram[cursor]);
      cursor := cursor + 1;
      if (c = 34) then
        Break;
      if (c = 13) then
      begin
        progErr(eEND);
        Exit;
      end;
      poke(regA, c);
      regA := regA + 1;
    end;
    poke(regA, 13)
end;

procedure moveString;
var y : integer; c : integer;
begin
    regB := rd(((arith + ap) - 4));
    regC := rd(((arith + ap) - 2));
    y := 0;
    while (y < 256) do
    begin
      c := peek((regC + y));
      poke((regB + y), c);
      if (c = 13) then
        Break;
      y := y + 1;
    end;
    ap := ap - 4
end;

procedure iString;
var y : integer; c : integer;
begin
    y := 0;
    while (y < 256) do
    begin
      c := Ord(ram[cursor + y]);
      poke((regA + y), c);
      if (c = 13) then
        Break;
      y := y + 1;
    end
end;

procedure doGetChar;
begin
    push((getChar and 255))
end;

{$S+}
procedure doGetLine;
begin
    if (runMod <> 0) then
      getLine(63)
    else
      getLine(62);
    cursor := lineInput
end;
{$S-}

procedure oHex4;
begin
    if (v < 10) then
      putChar((48 + v))
    else
      putChar(((65 - 10) + v))
end;

procedure pHex;
var h : integer;
begin
    h := (hi(regA) and 255);
    oHex4((h div 16));
    oHex4((h and 15));
    oHex4((((regA and 255)) div 16));
    oHex4((regA and 15))
end;

procedure pStringV;
var y : integer; c : integer;
begin
    y := 0;
    while (y < 256) do
    begin
      c := peek((regA + y));
      if ((c = 0) or (c = 13)) then
        Break;
      putChar(c);
      y := y + 1;
    end
end;

procedure pStringP;
var c : integer;
begin
    while true do
    begin
      c := Ord(ram[cursor]);
      if (c = 34) then
      begin
        cursor := cursor + 1;
        Exit;
      end;
      if (c = 13) then
      begin
        progErr(eEND);
        Exit;
      end;
      putChar(c);
      cursor := cursor + 1;
    end
end;

procedure vdu;
begin
    putChar((regA and 255))
end;

{$S+}
procedure listProg;
var y : integer;
begin
    resetCursor;
    ram[vL] := Chr(4);
    while (((Ord(ram[cursor]) and 128)) = 0) do
    begin
      regA := ((Ord(ram[cursor]) shl 8) + Ord(ram[cursor + 1]));
      pDec;
      putChar(32);
      y := 3;
      while (Ord(ram[cursor + y]) <> 13) do
      begin
        putChar(Ord(ram[cursor + y]));
        y := y + 1;
      end;
      newLine;
      cursor := cursor + (y + 1);
    end
end;
{$S-}

{$S+}
procedure editor;
var x : integer;
begin
    line := regA;
    x := 4;
    while (Ord(ram[svCursor + (x - 4)]) <> 13) do
      x := x + 1;
    if (x = 4) then
    begin
      if ((findlFlag and 128) <> 0) then
        Exit;
      deleteLine;
      Exit;
    end;
    if (((findlFlag and 128)) = 0) then
      deleteLine;
    insertNew(x)
end;
{$S-}

{$S+}
procedure insertNew;
var b : integer; c : integer; y : integer;
begin
    b := top;
    c := (top + x);
    top := c;
    while true do
    begin
      ram[c] := ram[b];
      if (b = cursor) then
        Break;
      b := b - 1;
      c := c - 1;
    end;
    ram[cursor] := Chr(hi(line));
    ram[cursor + 1] := Chr((line and 255));
    ram[cursor + 2] := Chr(x);
    cursor := cursor + 3;
    y := 0;
    while (y <= (x - 4)) do
    begin
      ram[cursor + y] := ram[svCursor + y];
      y := y + 1;
    end
end;
{$S-}

{$S+}
procedure deleteLine;
var b : integer; c : integer;
begin
    b := cursor;
    c := (cursor + Ord(ram[cursor + 2]));
    while true do
    begin
      ram[b] := ram[c];
      if (Ord(ram[c]) = 255) then
        Break;
      b := b + 1;
      c := c + 1;
    end;
    top := b
end;
{$S-}

{$S+}
procedure doLd;
begin
    if (loadText = 0) then
      progErr(eFILE)
end;
{$S-}

{$S+}
procedure doCh;
begin
    doLd;
    feedRun := 1
end;
{$S-}

{ remDiv: his 16 steps of shift and subtract on the magnitudes (unsigned): QUOT and REM }
function remDiv;
var a, b, i, sgn : integer;
    carry : boolean;
begin
  fixSigns;
  remDiv := 0;
  a := rd(arith + ap - 2);
  if a = 0 then
  begin
    progErr(eDIV0);
    Exit
  end;
  b := rd(arith + ap - 4);
  sgn := -32767 - 1;
  quot := 0;
  rem := 0;
  for i := 1 to 16 do
  begin
    carry := rem < 0;
    rem := rem shl 1;
    if b < 0 then rem := rem or 1;
    b := b shl 1;
    quot := quot shl 1;
    if carry or ((rem xor sgn) >= (a xor sgn)) then
    begin
      rem := rem - a;
      quot := quot or 1
    end
  end;
  ap := ap - 2;
  remDiv := 1
end;

{ MUL: the magnitudes multiplied, unsigned (VALU past 16 bits), then the sign. The product is
  kept on the stack as it grows, as his code does, so VALU leaves the low 16 bits there. }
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

{ NEXT v, after the checks: v + step, then v and the limit on the stack for GTR (both inverted
  for a negative step). In parts, so that each is a small method for asm. }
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
  regB := Ord(ram[vL + y]) + Ord(ram[vH + y]) shl 8 + Ord(ram[f + 3]) + Ord(ram[f + 4]) shl 8;
  ram[vL + y] := Chr(regB and 255);
  ram[vH + y] := Chr(hi(regB));
  nextPush(f, y)
end;
