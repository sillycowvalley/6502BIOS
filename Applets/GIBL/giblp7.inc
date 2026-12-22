{ giblp7.inc: part of giblp.pas (giblp.pas has the notes) }

{ Ctrl+C: the BIOS's break (Mem[$0644] is 0, so pas leaves it to giblp). 1
  (after BRK ERROR) if there was one. }
{$S+}
function checkInt;
begin
  checkInt := 0;
  if IsBreak then
  begin
    progErr(eBRK);
    checkInt := 1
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

procedure ml;
begin
  if n <= 19 then
    ml0(n)
  else if n <= 38 then
    ml1(n)
  else if n <= 57 then
    ml2(n)
  else
    ml3(n)
end;

{$S+}
{ The overlays: what runs between programs or seldom, each in a file beside
  giblp (giblp.001 ...) and loaded when it is called, all in one area of
  memory. Nothing but overlays may stand between them, here and in giblp8.inc,
  or there are two areas. Small code too. }

overlay procedure oldProg;
var y : integer;
begin
    resetCursor;
    y := (((Ord(ram[cursor + 2]) + 255)) and 255);
    if (Ord(ram[cursor + y]) <> 13) then
    begin
      progErr(eBAD);
      Exit;
    end;
    ram[cursor] := Chr(0);
    regA := (-1);
    findLine;
    top := cursor
end;

overlay procedure progStart;
var h : integer;
begin
    resetCursor;
    h := Ord(ram[cursor]);
    if ((h and 128) <> 0) then
    begin
      progFin;
      Exit;
    end;
    line := ((h shl 8) + Ord(ram[cursor + 1]));
    cursor := cursor + 3;
    runMod := 1
end;

overlay procedure listProg;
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
