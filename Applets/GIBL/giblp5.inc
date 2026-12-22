{ giblp5.inc: part of giblp.pas (giblp.pas has the notes) }

procedure andOP;
begin
    ram[arith + (ap - 4)] :=
      Chr((Ord(ram[arith + (ap - 2)]) and Ord(ram[arith + (ap - 4)])));
    ram[arith + (ap - 2)] :=
      Chr((Ord(ram[arith + (ap - 1)]) and Ord(ram[arith + (ap - 2)])));
    ap := ap - 2
end;

procedure orOP;
begin
    ram[arith + (ap - 4)] :=
      Chr((Ord(ram[arith + (ap - 2)]) or Ord(ram[arith + (ap - 4)])));
    ram[arith + (ap - 2)] :=
      Chr((Ord(ram[arith + (ap - 1)]) or Ord(ram[arith + (ap - 2)])));
    ap := ap - 2
end;

procedure eorOP;
begin
    ram[arith + (ap - 4)] :=
      Chr((Ord(ram[arith + (ap - 2)]) xor Ord(ram[arith + (ap - 4)])));
    ram[arith + (ap - 2)] :=
      Chr((Ord(ram[arith + (ap - 1)]) xor Ord(ram[arith + (ap - 2)])));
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
      begin
        getLine(62);
        foldLine
      end;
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
{$S-}

{ remDiv: his 16 steps of shift and subtract on the magnitudes (unsigned):
  QUOT and REM }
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

{$S+}
procedure getLine;
var iLen : integer; c : integer;
begin
    if (feeding <> 0) then
    begin
      if (feedLine <> 0) then
        Exit;
    end
    else if ((feedExit = 2) and (runMod = 0)) then
    begin
      quit := 1;
      Exit;
    end;
    putChar(prompt);
    iLen := 0;
    while true do
    begin
      c := getChar;
      if (c = 3) then
      begin
        putChar(92);
        newLine;
        putChar(prompt);
        iLen := 0;
      end
      else if (c = 4) then
      begin
        if (iLen = 0) then
        begin
          quit := 1;
          Exit;
        end;
      end
      else if (c = 27) then
        skipEscape
      else if ((c = 8) or (c = 127)) then
      begin
        if (iLen <> 0) then
        begin
          putChar(8);
          putChar(32);
          putChar(8);
          iLen := iLen - 1;
        end;
      end
      else if ((c = 13) or (c = 10)) then
      begin
        ram[lineInput + iLen] := Chr(13);
        newLine;
        Exit;
      end
      else if ((c >= 32) and (c < 127)) then
      begin
        if (iLen <> (maxLen - 1)) then
        begin
          ram[lineInput + iLen] := Chr(c);
          putChar(c);
          iLen := iLen + 1;
        end;
      end;
    end
end;
{$S-}
