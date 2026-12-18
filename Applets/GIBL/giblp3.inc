{ giblp3.inc: part of giblp.pas (giblp.pas has the notes) }

procedure testVar;
var c : integer; n : integer;
begin
    skipSpaces;
    c := Ord(ram[cursor]);
    if ((c < 64) or (c > 90)) then
    begin
      testFail;
      Exit;
    end;
    n := Ord(ram[cursor + 1]);
    if ((n >= 64) and (n < 90)) then
    begin
      testFail;
      Exit;
    end;
    cursor := cursor + 1;
    ram[arith + ap] := Chr((c and 31));
    ap := ap + 1;
    pc := pc + 2
end;

var tsY : integer; tsCh : integer;    { testStr's, at fixed addresses (faster than its frame) }

procedure testStr;
begin
    skipSpaces;
    tsY := 0;
    while true do
    begin
      tsCh := Ord(il[(pc + tsY)]);
      if (((tsCh and 127)) <> Ord(ram[cursor + tsY])) then
      begin
        pc := v;
        Exit;
      end;
      tsY := tsY + 1;
      if ((tsCh and 128) <> 0) then
        Break;
    end;
    cursor := cursor + tsY;
    pc := pc + tsY
end;

var ieLo : integer; ieH : integer; ieV : integer;    { ilExec's, at fixed addresses (faster than its frame) }

procedure ilExec;
begin
    while (quit = 0) do
    begin
      ieLo := Ord(il[pc]);
      ieH := Ord(il[(pc + 1)]);
      pc := pc + 2;
      ieV := ((((ieH and 31)) shl 8) + ieLo);
      if (((ieH and 224)) = 0) then
        ml(ieV)
      else if ((ieH and 32) <> 0) then
        testStr(ieV)
      else if ((ieH and 128) <> 0) then
      begin
        if (pcPtr = pcStackSize) then
          progErr(eNEST)
        else
        begin
          wr(((ws + wsPc) + pcPtr), pc);
          pcPtr := pcPtr + 2;
          pc := ieV;
        end;
      end
      else
        pc := ieV;
    end
end;

{$S+}
procedure clear;
var x : integer;
begin
    x := 0;
    while (x < 54) do
    begin
      ram[vL + x] := Chr(0);
      x := x + 1;
    end;
    ap := 0;
    doPtr := 0;
    sbrPtr := 0;
    forPtr := 0;
    runMod := 0;
    pcPtr := 0
end;
{$S-}

procedure storeV;
var y : integer;
begin
    y := Ord(ram[arith + (ap - 3)]);
    ram[vL + y] := ram[arith + (ap - 2)];
    ram[vH + y] := ram[arith + (ap - 1)];
    ap := ap - 3
end;

procedure loadV;
var y : integer;
begin
    y := Ord(ram[arith + (ap - 1)]);
    ram[arith + (ap - 1)] := ram[vL + y];
    ram[arith + ap] := ram[vH + y];
    ap := ap + 1
end;

procedure resetCursor;
begin
    cursor := page
end;

procedure saveCursor;
begin
    svCursor := cursor
end;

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
