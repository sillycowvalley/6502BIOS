{ giblp2.inc: part of giblp.pas (giblp.pas has the notes) }

procedure comment;
begin
    while (Ord(mem[cursor]) <> 13) do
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
label 99;
var c : integer; d : integer;
begin
    num := 0;
    regB := 0;
    while true do
    begin
      c := Ord(mem[cursor]);
      if ((c >= 65) and (c <= 70)) then
        d := (c - 55)
      else if ((c >= 48) and (c <= 57)) then
        d := (c and 15)
      else
      begin
        if (num = 0) then
        begin
          progErr(eSNTX);
          goto 99;
        end;
        push(regB);
        goto 99;
      end;
      regB := ((regB * 16) + d);
      num := num + 1;
      cursor := cursor + 1;
    end;
99:
end;

procedure runMode;
begin
    if (runMod = 0) then
      progErr(eSTMT)
end;

procedure stmtDone;
label 99;
var c : integer;
begin
    skipSpaces;
    c := Ord(mem[cursor]);
    if (c = 13) then
      goto 99;
    if (c = 58) then
    begin
      cursor := cursor + 1;
      goto 99;
    end;
    progErr(eCHAR);
99:
end;

procedure progFin;
begin
    runMod := 0;
    pc := ilStart
end;

procedure stmtNext;
label 99;
var h : integer;
begin
    if (runMod = 0) then
    begin
      progFin;
      goto 99;
    end;
    if (Ord(mem[cursor]) = 13) then
    begin
      h := Ord(mem[cursor + 1]);
      if ((h and 128) <> 0) then
      begin
        progFin;
        goto 99;
      end;
      line := ((h * 256) + Ord(mem[cursor + 2]));
      cursor := cursor + 4;
    end;
    pc := ilStatement;
99:
end;

procedure progStart;
label 99;
var h : integer;
begin
    resetCursor;
    h := Ord(mem[cursor]);
    if ((h and 128) <> 0) then
    begin
      progFin;
      goto 99;
    end;
    line := ((h * 256) + Ord(mem[cursor + 1]));
    cursor := cursor + 3;
    runMod := 1;
99:
end;

procedure doGoto;
label 99;
begin
    if (checkInt <> 0) then
      goto 99;
    if ((findlFlag and 128) <> 0) then
    begin
      progErr(eNOGO);
      goto 99;
    end;
    line := ((Ord(mem[cursor]) * 256) + Ord(mem[cursor + 1]));
    runMod := 1;
    cursor := cursor + 3;
    pc := ilStatement;
99:
end;

procedure saveDo;
label 99;
begin
    if (doPtr = 16) then
    begin
      progErr(eNEST);
      goto 99;
    end;
    wr(((ws + wsDo) + doPtr), (cursor));
    doPtr := doPtr + 2;
99:
end;

procedure untilOp;
label 99;
begin
    if (checkInt <> 0) then
      goto 99;
    if (doPtr = 0) then
    begin
      progErr(eUNTL);
      goto 99;
    end;
    if (regA <> 0) then
    begin
      doPtr := doPtr - 2;
      goto 99;
    end;
    cursor := (rd((((ws + wsDo) + doPtr) - 2)));
99:
end;

procedure saveSub;
label 99;
var p : integer;
begin
    if (sbrPtr = 16) then
    begin
      progErr(eNEST);
      goto 99;
    end;
    p := ((ws + wsSbr) + sbrPtr);
    mem[p] := Chr(((cursor) and 255));
    if (runMod = 0) then
      mem[p + 1] := Chr(255)
    else
      mem[p + 1] := Chr(hi((cursor)));
    sbrPtr := sbrPtr + 2;
99:
end;

procedure returnSub;
label 99;
var p : integer;
begin
    if (sbrPtr = 0) then
    begin
      progErr(eRTRN);
      goto 99;
    end;
    sbrPtr := sbrPtr - 2;
    p := ((ws + wsSbr) + sbrPtr);
    cursor := (rd(p));
    if ((Ord(mem[p + 1]) and 128) <> 0) then
      runMod := 0;
99:
end;

procedure saveFor;
label 99;
var f : integer;
begin
    if (forPtr = 56) then
    begin
      progErr(eNEST);
      goto 99;
    end;
    f := ((ws + wsFor) + forPtr);
    mem[f] := mem[arith + (ap - 7)];
    mem[f + 1] := mem[arith + (ap - 4)];
    mem[f + 2] := mem[arith + (ap - 3)];
    mem[f + 3] := mem[arith + (ap - 2)];
    mem[f + 4] := mem[arith + (ap - 1)];
    wr((f + 5), (cursor));
    forPtr := forPtr + 7;
    ap := ap - 4;
99:
end;

procedure nextV;
label 99;
var f : integer; y : integer; step : integer; k : integer;
begin
    if (forPtr = 0) then
    begin
      progErr(eNEXT);
      goto 99;
    end;
    f := (((ws + wsFor) + forPtr) - 7);
    y := Ord(mem[arith + (ap - 1)]);
    if (y <> Ord(mem[f])) then
    begin
      progErr(eFOR);
      goto 99;
    end;
    ap := ap - 1;
    step := (Ord(mem[f + 3]) + (Ord(mem[f + 4]) * 256));
    regB := ((Ord(mem[vL + y]) + (Ord(mem[vH + y]) * 256)) + step);
    mem[vL + y] := Chr((regB and 255));
    mem[vH + y] := Chr(hi(regB));
    mem[arith + ap] := mem[vL + y];
    mem[arith + (ap + 1)] := mem[vH + y];
    mem[arith + (ap + 2)] := mem[f + 1];
    mem[arith + (ap + 3)] := mem[f + 2];
    ap := ap + 4;
    if ((Ord(mem[f + 4]) and 128) <> 0) then
    begin
      k := 1;
      while (k <= 4) do
      begin
        mem[arith + (ap - k)] := Chr((255 - Ord(mem[arith + (ap - k)])));
        k := k + 1;
      end;
    end;
99:
end;

procedure nextV1;
label 99;
begin
    if (checkInt <> 0) then
      goto 99;
    if (((regA and 255)) = 0) then
    begin
      cursor := (rd((((ws + wsFor) + forPtr) - 2)));
      goto 99;
    end;
    forPtr := forPtr - 7;
99:
end;

procedure doIF;
label 99;
begin
    if (regA <> 0) then
      goto 99;
    while (Ord(mem[cursor]) <> 13) do
      cursor := cursor + 1;
    stmtNext;
99:
end;

procedure findLine;
label 99;
var h : integer; ah : integer; al : integer;
begin
    ah := (hi(regA) and 255);
    al := (regA and 255);
    resetCursor;
    while true do
    begin
      h := Ord(mem[cursor]);
      if ((h and 128) <> 0) then
      begin
        findlFlag := 128;
        goto 99;
      end;
      if ((h = ah) and (Ord(mem[cursor + 1]) = al)) then
      begin
        findlFlag := 0;
        goto 99;
      end;
      if (ah < h) then
      begin
        findlFlag := 128;
        goto 99;
      end;
      if ((ah = h) and (al < Ord(mem[cursor + 1]))) then
      begin
        findlFlag := 128;
        goto 99;
      end;
      cursor := cursor + Ord(mem[cursor + 2]);
    end;
99:
end;

procedure syntaxErr;
begin
    progErr(eSNTX)
end;

procedure ADD;
label 99;
var r : longint;
begin
    r := rd(((arith + ap) - 4));
    r := (r + rd(((arith + ap) - 2)));
    wr(((arith + ap) - 4), r);
    if ((r > 32767) or (r < (-32768))) then
    begin
      progErr(eVALU);
      goto 99;
    end;
    ap := ap - 2;
99:
end;

procedure SUB;
label 99;
var r : longint;
begin
    r := rd(((arith + ap) - 4));
    r := (r - rd(((arith + ap) - 2)));
    wr(((arith + ap) - 4), r);
    if ((r > 32767) or (r < (-32768))) then
    begin
      progErr(eVALU);
      goto 99;
    end;
    ap := ap - 2;
99:
end;

procedure flipSign;
begin
    wr(p, (0 - rd(p)))
end;

procedure fixSigns;
begin
    num := 0;
    if ((Ord(mem[arith + (ap - 1)]) and 128) <> 0) then
    begin
      flipSign(((arith + ap) - 2));
      num := num + 1;
    end;
    if ((Ord(mem[arith + (ap - 3)]) and 128) <> 0) then
    begin
      flipSign(((arith + ap) - 4));
      num := num + 1;
    end
end;

procedure MUL;
label 1, 99;
var b : longint; c : longint; p : longint;
begin
    fixSigns;
    b := (rd(((arith + ap) - 4)) and 65535);
    c := (rd(((arith + ap) - 2)) and 65535);
    p := 0;
    wr(((arith + ap) - 4), 0);
    while (c <> 0) do
    begin
      if ((c and 1) <> 0) then
      begin
        p := (p + b);
        if (p > 65535) then
        begin
          wr(((arith + ap) - 4), p);
          progErr(eVALU);
          goto 99;
        end;
        wr(((arith + ap) - 4), p);
      end;
      c := (c div 2);
      b := (((b * 2)) and 65535);
      if (b = 0) then
        goto 1;
    end;
    1:;
    ap := ap - 2;
    if ((num and 1) <> 0) then
      flipSign(((arith + ap) - 2));
99:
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
