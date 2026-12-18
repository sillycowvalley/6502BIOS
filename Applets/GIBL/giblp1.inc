{ giblp1.inc: part of giblp.pas (giblp.pas has the notes) }

{ GIBL's memory: ? and ! reach RAM, the address taken modulo its size }
function peek(a : integer) : integer;
begin
  peek := Ord(ram[a and memMask])
end;

procedure poke(a, v : integer);
begin
  ram[a and memMask] := Chr(v and 255)
end;

{ the high byte of a 16-bit value }
function hi(v : integer) : integer;
begin
  hi := (v shr 8) and 255
end;

function rd(p : integer) : integer;
begin
  rd := Ord(ram[p]) + Ord(ram[p + 1]) shl 8
end;

procedure wr(p, v : integer);
begin
  ram[p] := Chr(v and 255);
  ram[p + 1] := Chr(hi(v))
end;

{ system: his putChar, newLine, getChar, putStr, checkInt (gibl.asm's system-hopper) }

procedure putChar(c : integer);
begin
  if saving <> 0 then
    Write(outFile, Chr(c))
  else
    Write(Chr(c))
end;

procedure newLine;
begin
  putChar(10)
end;

{ putStr: MSG }
procedure putMsg;
var i : integer;
begin
  for i := 1 to Length(msg) do
    putChar(Ord(msg[i]))
end;

{ a key, not shown; Ctrl+C (the BIOS's break, which is not a key) as 3 }
function getChar : integer;
var ch : char;
begin
  getChar := 3;
  while not KeyPressed do
    if IsBreak then Exit;
  Read(Kbd, ch);
  getChar := Ord(ch)
end;

function checkInt : integer; forward;

{ !160: the BIOS's clock in hundredths of a second }
function centiSeconds : integer;
begin
  centiSeconds := Millis div 10
end;

procedure progErr(e : integer); forward;
procedure testNum; forward;
procedure pDec; forward;
procedure getName; forward;
function loadText : integer; forward;
procedure doSv; forward;
procedure doDir; forward;
procedure ml(n : integer); forward;
function feedLine : integer; forward;
procedure callML; forward;
function remDiv : integer; forward;
procedure MUL; forward;
procedure nextV; forward;

procedure getLine(prompt : integer); forward;
procedure push(v : integer); forward;
procedure skipSpaces; forward;
procedure testFail; forward;
procedure ilReturn; forward;
procedure testVar; forward;
procedure testStr(v : integer); forward;
procedure ilExec; forward;
procedure clear; forward;
procedure storeV; forward;
procedure loadV; forward;
procedure resetCursor; forward;
procedure saveCursor; forward;
procedure restoreCursor; forward;
procedure popAE; forward;
procedure push1; forward;
procedure newProg; forward;
procedure oldProg; forward;
procedure pokeCommon; forward;
procedure pokeByte; forward;
procedure pokeWord; forward;
procedure peekCommon; forward;
procedure peekByte; forward;
procedure peekWord; forward;
procedure comment; forward;
procedure getTop; forward;
procedure getPage; forward;
procedure getHex; forward;
procedure runMode; forward;
procedure stmtDone; forward;
procedure progFin; forward;
procedure stmtNext; forward;
procedure progStart; forward;
procedure doGoto; forward;
procedure saveDo; forward;
procedure untilOp; forward;
procedure saveSub; forward;
procedure returnSub; forward;
procedure saveFor; forward;
procedure nextV1; forward;
procedure doIF; forward;
procedure findLine; forward;
procedure syntaxErr; forward;
procedure ADD; forward;
procedure SUB; forward;
procedure flipSign(p : integer); forward;
procedure fixSigns; forward;
procedure NEG; forward;
procedure divOp; forward;
procedure modOp; forward;
procedure getRnd; forward;
procedure seedRnd; forward;
procedure pushResult(r : integer); forward;
function testEq : integer; forward;
function multiCmp : integer; forward;
procedure NEQ; forward;
procedure EQ; forward;
procedure LSS; forward;
procedure LEQ; forward;
procedure GTR; forward;
procedure GEQ; forward;
procedure andOP; forward;
procedure orOP; forward;
procedure eorOP; forward;
procedure notOP; forward;
procedure putString; forward;
procedure moveString; forward;
procedure iString; forward;
procedure doGetChar; forward;
procedure doGetLine; forward;
procedure oHex4(v : integer); forward;
procedure pHex; forward;
procedure pStringV; forward;
procedure pStringP; forward;
procedure vdu; forward;
procedure listProg; forward;
procedure editor; forward;
procedure insertNew(x : integer); forward;
procedure deleteLine; forward;
procedure doLd; forward;
procedure doCh; forward;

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

procedure push;
begin
    ram[arith + ap] := Chr((v and 255));
    ram[arith + (ap + 1)] := Chr(hi(v));
    ap := ap + 2
end;

procedure skipSpaces;
begin
    while (Ord(ram[cursor]) = 32) do
      cursor := cursor + 1
end;

procedure testFail;
begin
    pc := (Ord(il[pc]) + (Ord(il[(pc + 1)]) shl 8))
end;

procedure ilReturn;
begin
    pcPtr := pcPtr - 2;
    pc := rd(((ws + wsPc) + pcPtr))
end;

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
