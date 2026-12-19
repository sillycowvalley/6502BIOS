{ giblp7.inc: part of giblp.pas (giblp.pas has the notes) }

{ the file FNAME, to be typed in from the top of the program's block. 1 if it
  was. }
function loadText;
var p, q, n, c : integer;
    ch : char;
begin
  loadText := 0;
  Assign(inFile, fname);
  {$I-}
  Reset(inFile);
  {$I+}
  if IOResult <> 0 then Exit;
  p := top + 1;
  n := 0;
  while not Eof(inFile) do
  begin
    if Eoln(inFile) then
    begin
      ReadLn(inFile);
      c := 10
    end
    else
    begin
      Read(inFile, ch);
      c := Ord(ch)
    end;
    if p + n >= memEnd then
    begin
      Close(inFile);
      Exit
    end;
    ram[p + n] := Chr(c);
    n := n + 1
  end;
  Close(inFile);
  feedPtr := memEnd - n;
  q := memEnd;
  while n > 0 do
  begin
    n := n - 1;
    q := q - 1;
    ram[q] := ram[p + n]
  end;
  feeding := 1;
  loadText := 1
end;

procedure doSv;
var c, y, width : integer;
begin
  Assign(outFile, fname);
  {$I-}
  Rewrite(outFile);
  {$I+}
  if IOResult <> 0 then
  begin
    progErr(eFILE);
    Exit
  end;
  c := cursor;
  width := Ord(ram[vL]);
  ram[vL] := Chr(0);
  saving := 1;
  resetCursor;
  while (Ord(ram[cursor]) and 128) = 0 do
  begin
    regA := Ord(ram[cursor]) shl 8 + Ord(ram[cursor + 1]);
    pDec;
    y := 3;
    while Ord(ram[cursor + y]) <> 13 do
    begin
      putChar(Ord(ram[cursor + y]));
      y := y + 1
    end;
    newLine;
    cursor := cursor + y + 1
  end;
  saving := 0;
  ram[vL] := Chr(width);
  cursor := c;
  {$I-}
  Close(outFile);
  {$I+}
  if IOResult <> 0 then progErr(eFILE)
end;

{ Ctrl+C: the BIOS's break (Mem[$0644] is 0, so pas leaves it to giblp). 1
  (after BRK ERROR) if there was one. }
function checkInt;
begin
  checkInt := 0;
  if IsBreak then
  begin
    progErr(eBRK);
    checkInt := 1
  end
end;

{ DIR: the current folder, one name a line (a folder's with '/') }
procedure doDir;
var n, i : integer;
begin
  n := 0;
  dname := DirEntry('', n);
  while dname <> '' do
  begin
    for i := 1 to Length(dname) do
      putChar(Ord(dname[i]));
    newLine;
    n := n + 1;
    dname := DirEntry('', n)
  end
end;

{$S-}
{ the handlers by number, as the IL names them: in four, so that each is a
  small method for asm }
procedure ml0(n : integer);
begin
  if n <= 9 then
  begin
    if n <= 4 then
    begin
      if n <= 2 then
        if n = 1 then clear else newProg
      else
        if n = 3 then newLine else doGetLine
    end
    else
    begin
      if n <= 6 then
        if n = 5 then testNum else saveCursor
      else
      begin
        if n <= 7 then
          popAE
        else
          if n = 8 then findLine else editor
      end
    end
  end
  else
  begin
    if n <= 14 then
    begin
      if n <= 11 then
        if n = 10 then resetCursor else listProg
      else
      begin
        if n <= 12 then
          stmtDone
        else
          if n = 13 then stmtNext else oldProg
      end
    end
    else
    begin
      if n <= 16 then
        if n = 15 then doDir else getName
      else
      begin
        if n <= 17 then
          doLd
        else
          if n = 18 then doSv else progStart
      end
    end
  end
end;

procedure ml1(n : integer);
begin
  if n <= 28 then
  begin
    if n <= 23 then
    begin
      if n <= 21 then
        if n = 20 then testVar else storeV
      else
        if n = 22 then pokeByte else pokeWord
    end
    else
    begin
      if n <= 25 then
        if n = 24 then doIF else runMode
      else
      begin
        if n <= 26 then
          untilOp
        else
          if n = 27 then saveDo else saveSub
      end
    end
  end
  else
  begin
    if n <= 33 then
    begin
      if n <= 30 then
        if n = 29 then doGoto else returnSub
      else
      begin
        if n <= 31 then
          nextV
        else
          if n = 32 then nextV1 else push1
      end
    end
    else
    begin
      if n <= 35 then
        if n = 34 then saveFor else seedRnd
      else
      begin
        if n <= 36 then
          putString
        else
          if n = 37 then moveString else pStringP
      end
    end
  end
end;

procedure ml2(n : integer);
begin
  if n <= 47 then
  begin
    if n <= 42 then
    begin
      if n <= 40 then
        if n = 39 then pStringV else pHex
      else
        if n = 41 then pDec else vdu
    end
    else
    begin
      if n <= 44 then
        if n = 43 then restoreCursor else iString
      else
      begin
        if n <= 45 then
          progFin
        else
          if n = 46 then callML else comment
      end
    end
  end
  else
  begin
    if n <= 52 then
    begin
      if n <= 49 then
        if n = 48 then doCh else syntaxErr
      else
      begin
        if n <= 50 then
          EQ
        else
          if n = 51 then LEQ else NEQ
      end
    end
    else
    begin
      if n <= 54 then
        if n = 53 then LSS else GEQ
      else
      begin
        if n <= 55 then
          GTR
        else
          if n = 56 then NEG else ADD
      end
    end
  end
end;

procedure ml3(n : integer);
begin
  if n <= 65 then
  begin
    if n <= 61 then
    begin
      if n <= 59 then
        if n = 58 then SUB else orOP
      else
        if n = 60 then eorOP else ilReturn
    end
    else
    begin
      if n <= 63 then
        if n = 62 then MUL else divOp
      else
        if n = 64 then modOp else andOP
    end
  end
  else
  begin
    if n <= 69 then
    begin
      if n <= 67 then
        if n = 66 then loadV else getHex
      else
        if n = 68 then peekByte else peekWord
    end
    else
    begin
      if n <= 71 then
        if n = 70 then notOP else doGetChar
      else
      begin
        if n <= 72 then
          getTop
        else
          if n = 73 then getPage else getRnd
      end
    end
  end
end;
