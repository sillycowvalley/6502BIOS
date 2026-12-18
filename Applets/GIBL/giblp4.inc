{ giblp4.inc: part of giblp.pas (giblp.pas has the notes) }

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
