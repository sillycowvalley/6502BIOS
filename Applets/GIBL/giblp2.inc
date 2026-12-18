{ giblp2.inc: part of giblp.pas (giblp.pas has the notes) }

procedure restoreCursor;
begin
    cursor := svCursor
end;

procedure popAE;
begin
    ap := ap - 2;
    regA := rd((arith + ap))
end;

procedure push1;
begin
    push(1)
end;

{$S+}
procedure newProg;
begin
    resetCursor;
    ram[cursor] := Chr(255);
    top := cursor
end;
{$S-}

{$S+}
procedure oldProg;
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
{$S-}

procedure pokeCommon;
begin
    regB := rd(((arith + ap) - 2));
    regC := rd(((arith + ap) - 4));
    ap := ap - 4;
    poke(regC, (regB and 255))
end;

procedure pokeByte;
begin
    pokeCommon
end;

procedure pokeWord;
begin
    if (rd(((arith + ap) - 4)) = 160) then
    begin
      ap := ap - 4;
      timerBase := (centiSeconds - rd(((arith + ap) + 2)));
    end
    else
    begin
      pokeCommon;
      poke((regC + 1), hi(regB));
    end
end;

procedure peekCommon;
begin
    regC := rd(((arith + ap) - 2));
    ram[arith + (ap - 2)] := Chr(peek(regC))
end;

procedure peekByte;
begin
    peekCommon;
    ram[arith + (ap - 1)] := Chr(0)
end;

procedure peekWord;
var t : integer;
begin
    peekCommon;
    if (regC = 160) then
    begin
      t := (centiSeconds - timerBase);
      wr(((arith + ap) - 2), t);
      Exit;
    end;
    ram[arith + (ap - 1)] := Chr(peek((regC + 1)))
end;

procedure comment;
begin
    while (Ord(ram[cursor]) <> 13) do
      cursor := cursor + 1
end;

procedure getTop;
begin
    push(((top) + 1))
end;

procedure getPage;
begin
    push((page))
end;

procedure getHex;
var c : integer; d : integer;
begin
    num := 0;
    regB := 0;
    while true do
    begin
      c := Ord(ram[cursor]);
      if ((c >= 65) and (c <= 70)) then
        d := (c - 55)
      else if ((c >= 48) and (c <= 57)) then
        d := (c and 15)
      else
      begin
        if (num = 0) then
        begin
          progErr(eSNTX);
          Exit;
        end;
        push(regB);
        Exit;
      end;
      regB := ((regB * 16) + d);
      num := num + 1;
      cursor := cursor + 1;
    end
end;

procedure runMode;
begin
    if (runMod = 0) then
      progErr(eSTMT)
end;

procedure stmtDone;
var c : integer;
begin
    skipSpaces;
    c := Ord(ram[cursor]);
    if (c = 13) then
      Exit;
    if (c = 58) then
    begin
      cursor := cursor + 1;
      Exit;
    end;
    progErr(eCHAR)
end;

procedure progFin;
begin
    runMod := 0;
    pc := ilStart
end;

procedure stmtNext;
var h : integer;
begin
    if (runMod = 0) then
    begin
      progFin;
      Exit;
    end;
    if (Ord(ram[cursor]) = 13) then
    begin
      h := Ord(ram[cursor + 1]);
      if ((h and 128) <> 0) then
      begin
        progFin;
        Exit;
      end;
      line := ((h shl 8) + Ord(ram[cursor + 2]));
      cursor := cursor + 4;
    end;
    pc := ilStatement
end;

{$S+}
procedure progStart;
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
{$S-}

procedure doGoto;
begin
    if (checkInt <> 0) then
      Exit;
    if ((findlFlag and 128) <> 0) then
    begin
      progErr(eNOGO);
      Exit;
    end;
    line := ((Ord(ram[cursor]) shl 8) + Ord(ram[cursor + 1]));
    runMod := 1;
    cursor := cursor + 3;
    pc := ilStatement
end;

procedure saveDo;
begin
    if (doPtr = 16) then
    begin
      progErr(eNEST);
      Exit;
    end;
    wr(((ws + wsDo) + doPtr), (cursor));
    doPtr := doPtr + 2
end;

procedure untilOp;
begin
    if (checkInt <> 0) then
      Exit;
    if (doPtr = 0) then
    begin
      progErr(eUNTL);
      Exit;
    end;
    if (regA <> 0) then
    begin
      doPtr := doPtr - 2;
      Exit;
    end;
    cursor := (rd((((ws + wsDo) + doPtr) - 2)))
end;

procedure saveSub;
var p : integer;
begin
    if (sbrPtr = 16) then
    begin
      progErr(eNEST);
      Exit;
    end;
    p := ((ws + wsSbr) + sbrPtr);
    ram[p] := Chr(((cursor) and 255));
    if (runMod = 0) then
      ram[p + 1] := Chr(255)
    else
      ram[p + 1] := Chr(hi((cursor)));
    sbrPtr := sbrPtr + 2
end;

procedure returnSub;
var p : integer;
begin
    if (sbrPtr = 0) then
    begin
      progErr(eRTRN);
      Exit;
    end;
    sbrPtr := sbrPtr - 2;
    p := ((ws + wsSbr) + sbrPtr);
    cursor := (rd(p));
    if ((Ord(ram[p + 1]) and 128) <> 0) then
      runMod := 0
end;

procedure saveFor;
var f : integer;
begin
    if (forPtr = 56) then
    begin
      progErr(eNEST);
      Exit;
    end;
    f := ((ws + wsFor) + forPtr);
    ram[f] := ram[arith + (ap - 7)];
    ram[f + 1] := ram[arith + (ap - 4)];
    ram[f + 2] := ram[arith + (ap - 3)];
    ram[f + 3] := ram[arith + (ap - 2)];
    ram[f + 4] := ram[arith + (ap - 1)];
    wr((f + 5), (cursor));
    forPtr := forPtr + 7;
    ap := ap - 4
end;

procedure nextV1;
begin
    if (checkInt <> 0) then
      Exit;
    if (((regA and 255)) = 0) then
    begin
      cursor := (rd((((ws + wsFor) + forPtr) - 2)));
      Exit;
    end;
    forPtr := forPtr - 7
end;

procedure doIF;
begin
    if (regA <> 0) then
      Exit;
    while (Ord(ram[cursor]) <> 13) do
      cursor := cursor + 1;
    stmtNext
end;

procedure findLine;
var h : integer; ah : integer; al : integer;
begin
    ah := (hi(regA) and 255);
    al := (regA and 255);
    resetCursor;
    while true do
    begin
      h := Ord(ram[cursor]);
      if ((h and 128) <> 0) then
      begin
        findlFlag := 128;
        Exit;
      end;
      if ((h = ah) and (Ord(ram[cursor + 1]) = al)) then
      begin
        findlFlag := 0;
        Exit;
      end;
      if (ah < h) then
      begin
        findlFlag := 128;
        Exit;
      end;
      if ((ah = h) and (al < Ord(ram[cursor + 1]))) then
      begin
        findlFlag := 128;
        Exit;
      end;
      cursor := cursor + Ord(ram[cursor + 2]);
    end
end;

procedure syntaxErr;
begin
    progErr(eSNTX)
end;

procedure ADD;
var r : longint;
begin
    r := rd(((arith + ap) - 4));
    r := (r + rd(((arith + ap) - 2)));
    wr(((arith + ap) - 4), r);
    if ((r > 32767) or (r < (-32768))) then
    begin
      progErr(eVALU);
      Exit;
    end;
    ap := ap - 2
end;

procedure SUB;
var r : longint;
begin
    r := rd(((arith + ap) - 4));
    r := (r - rd(((arith + ap) - 2)));
    wr(((arith + ap) - 4), r);
    if ((r > 32767) or (r < (-32768))) then
    begin
      progErr(eVALU);
      Exit;
    end;
    ap := ap - 2
end;

procedure flipSign;
begin
    wr(p, (0 - rd(p)))
end;

procedure fixSigns;
begin
    num := 0;
    if ((Ord(ram[arith + (ap - 1)]) and 128) <> 0) then
    begin
      flipSign(((arith + ap) - 2));
      num := num + 1;
    end;
    if ((Ord(ram[arith + (ap - 3)]) and 128) <> 0) then
    begin
      flipSign(((arith + ap) - 4));
      num := num + 1;
    end
end;

procedure NEG;
begin
    flipSign(((arith + ap) - 2))
end;

procedure divOp;
begin
    if (remDiv <> 0) then
      wr(((arith + ap) - 2), quot);
    if ((num and 1) <> 0) then
      flipSign(((arith + ap) - 2))
end;

procedure modOp;
begin
    if (remDiv <> 0) then
      wr(((arith + ap) - 2), rem);
    if ((num and 1) <> 0) then
      flipSign(((arith + ap) - 2))
end;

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
    ram[arith + ap] := Chr((y xor rndX));
    ram[arith + (ap + 1)] := Chr((y and 127));
    ap := ap + 2
end;

procedure seedRnd;
begin
    rndX := ((regA and 255)) and 255;
    rndY := (hi(regA)) and 255
end;
