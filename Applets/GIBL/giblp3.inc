{ giblp3.inc: part of giblp.pas (giblp.pas has the notes) }

procedure getRnd;
var t : integer; c : integer; y : integer;
begin
    t := (17 + rndX);
    rndX := ((t and 255)) and 255;
    c := 0;
    if (t > 255) then
      c := 1;
    t := ((rndX + rndY) + c);
    rndY := ((t and 255)) and 255;
    c := 0;
    if ((rndY and 128) <> 0) then
      c := 1;
    t := ((((((rndY * 2)) and 255)) + rndX) + c);
    y := (t and 255);
    mem[arith + ap] := Chr((y xor rndX));
    mem[arith + (ap + 1)] := Chr((y and 127));
    ap := ap + 2
end;

procedure seedRnd;
begin
    rndX := ((regA and 255)) and 255;
    rndY := (hi(regA)) and 255
end;

procedure pushResult;
begin
    mem[arith + (ap - 4)] := Chr(r);
    mem[arith + (ap - 3)] := Chr(0);
    ap := ap - 2;
    ilReturn
end;

function testEq;
label 99;
begin
    if (Ord(mem[arith + (ap - 4)]) <> Ord(mem[arith + (ap - 2)])) then
    begin
      testEq := 0;
      goto 99;
    end;
    testEq := Ord((Ord(mem[arith + (ap - 3)]) = Ord(mem[arith + (ap - 1)])));
    goto 99;
99:
end;

function multiCmp;
label 99;
var f : integer;
begin
    regA := (rd(((arith + ap) - 4)) - rd(((arith + ap) - 2)));
    f := 0;
    if (regA = 0) then
      f := 1;
    if ((hi(regA) and 128) <> 0) then
      f := (f or 2);
    num := f;
    multiCmp := f;
    goto 99;
99:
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
    mem[arith + (ap - 4)] := Chr((Ord(mem[arith + (ap - 2)]) and Ord(mem[arith + (ap - 4)])));
    mem[arith + (ap - 2)] := Chr((Ord(mem[arith + (ap - 1)]) and Ord(mem[arith + (ap - 2)])));
    ap := ap - 2
end;

procedure orOP;
begin
    mem[arith + (ap - 4)] := Chr((Ord(mem[arith + (ap - 2)]) or Ord(mem[arith + (ap - 4)])));
    mem[arith + (ap - 2)] := Chr((Ord(mem[arith + (ap - 1)]) or Ord(mem[arith + (ap - 2)])));
    ap := ap - 2
end;

procedure eorOP;
begin
    mem[arith + (ap - 4)] := Chr((Ord(mem[arith + (ap - 2)]) xor Ord(mem[arith + (ap - 4)])));
    mem[arith + (ap - 2)] := Chr((Ord(mem[arith + (ap - 1)]) xor Ord(mem[arith + (ap - 2)])));
    ap := ap - 2
end;

procedure notOP;
begin
    if (((Ord(mem[arith + (ap - 2)]) or Ord(mem[arith + (ap - 1)]))) = 0) then
      mem[arith + (ap - 2)] := Chr(1)
    else
    begin
      mem[arith + (ap - 2)] := Chr(0);
      mem[arith + (ap - 1)] := Chr(0);
    end
end;

procedure putString;
label 1, 99;
var c : integer;
begin
    while true do
    begin
      c := Ord(mem[cursor]);
      cursor := cursor + 1;
      if (c = 34) then
        goto 1;
      if (c = 13) then
      begin
        progErr(eEND);
        goto 99;
      end;
      poke(regA, c);
      regA := regA + 1;
    end;
    1:;
    poke(regA, 13);
99:
end;

procedure moveString;
label 1;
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
        goto 1;
      y := y + 1;
    end;
    1:;
    ap := ap - 4
end;

procedure iString;
label 1;
var y : integer; c : integer;
begin
    y := 0;
    while (y < 256) do
    begin
      c := Ord(mem[cursor + y]);
      poke((regA + y), c);
      if (c = 13) then
        goto 1;
      y := y + 1;
    end;
    1:
end;

procedure doGetChar;
begin
    push((getChar and 255))
end;

procedure doGetLine;
begin
    if (runMod <> 0) then
      getLine(63)
    else
      getLine(62);
    cursor := lineInput
end;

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
label 1;
var y : integer; c : integer;
begin
    y := 0;
    while (y < 256) do
    begin
      c := peek((regA + y));
      if ((c = 0) or (c = 13)) then
        goto 1;
      putChar(c);
      y := y + 1;
    end;
    1:
end;

procedure pStringP;
label 99;
var c : integer;
begin
    while true do
    begin
      c := Ord(mem[cursor]);
      if (c = 34) then
      begin
        cursor := cursor + 1;
        goto 99;
      end;
      if (c = 13) then
      begin
        progErr(eEND);
        goto 99;
      end;
      putChar(c);
      cursor := cursor + 1;
    end;
99:
end;

procedure vdu;
begin
    putChar((regA and 255))
end;

procedure listProg;
var y : integer;
begin
    resetCursor;
    mem[vL] := Chr(4);
    while (((Ord(mem[cursor]) and 128)) = 0) do
    begin
      regA := ((Ord(mem[cursor]) * 256) + Ord(mem[cursor + 1]));
      pDec;
      putChar(32);
      y := 3;
      while (Ord(mem[cursor + y]) <> 13) do
      begin
        putChar(Ord(mem[cursor + y]));
        y := y + 1;
      end;
      newLine;
      cursor := cursor + (y + 1);
    end
end;

procedure editor;
label 99;
var x : integer;
begin
    line := regA;
    x := 4;
    while (Ord(mem[svCursor + (x - 4)]) <> 13) do
      x := x + 1;
    if (x = 4) then
    begin
      if ((findlFlag and 128) <> 0) then
        goto 99;
      deleteLine;
      goto 99;
    end;
    if (((findlFlag and 128)) = 0) then
      deleteLine;
    insertNew(x);
99:
end;

procedure insertNew;
label 1;
var b : integer; c : integer; y : integer;
begin
    b := top;
    c := (top + x);
    top := c;
    while true do
    begin
      mem[c] := mem[b];
      if (b = cursor) then
        goto 1;
      b := b - 1;
      c := c - 1;
    end;
    1:;
    mem[cursor] := Chr(hi(line));
    mem[cursor + 1] := Chr((line and 255));
    mem[cursor + 2] := Chr(x);
    cursor := cursor + 3;
    y := 0;
    while (y <= (x - 4)) do
    begin
      mem[cursor + y] := mem[svCursor + y];
      y := y + 1;
    end
end;

procedure deleteLine;
label 1;
var b : integer; c : integer;
begin
    b := cursor;
    c := (cursor + Ord(mem[cursor + 2]));
    while true do
    begin
      mem[b] := mem[c];
      if (Ord(mem[c]) = 255) then
        goto 1;
      b := b + 1;
      c := c + 1;
    end;
    1:;
    top := b
end;

procedure doLd;
begin
    if (loadText = 0) then
      progErr(eFILE)
end;

procedure doCh;
begin
    doLd;
    feedRun := 1
end;

{ remDiv: his 16 steps of shift and subtract on the magnitudes (unsigned): QUOT and REM }
function remDiv;
label 99;
var a, b, i, sgn : integer;
    carry : boolean;
begin
  fixSigns;
  remDiv := 0;
  a := rd(arith + ap - 2);
  if a = 0 then
  begin
    progErr(eDIV0);
    goto 99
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
  remDiv := 1;
99:
end;

{ CALL: Pascal cannot run machine code }
procedure callML;
begin
  progErr(eSTMT)
end;

procedure progErr;
var i, k : integer;
begin
  newLine;
  i := errBase;
  for k := 1 to e do                    { scan to the message }
  begin
    while (Ord(il[i]) and 128) = 0 do
      i := i + 1;
    i := i + 1
  end;
  while (Ord(il[i]) and 128) = 0 do
  begin
    putChar(Ord(il[i]));
    i := i + 1
  end;
  putChar(Ord(il[i]) and 127);
  if e <> eBRK then
  begin
    msg := ' ERROR';
    putMsg
  end;
  if runMod <> 0 then
  begin
    msg := ' AT ';
    putMsg;
    regA := line;
    pDec
  end;
  progFin
end;
