{ giblp1.inc: part of giblp.pas (giblp.pas has the notes) }

{ GIBL's memory: ? and ! reach MEM, the address taken modulo its size }
function peek(a : integer) : integer;
begin
  peek := Ord(mem[a and memMask])
end;

procedure poke(a, v : integer);
begin
  mem[a and memMask] := Chr(v and 255)
end;

{ the high byte of a 16-bit value }
function hi(v : integer) : integer;
begin
  hi := (v shr 8) and 255
end;

function rd(p : integer) : integer;
begin
  rd := Ord(mem[p]) + Ord(mem[p + 1]) * 256
end;

procedure wr(p, v : integer);
begin
  mem[p] := Chr(v and 255);
  mem[p + 1] := Chr(hi(v))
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

{ a key: from the line pas's input has typed }
function getChar : integer;
var ch : char;
begin
  Read(ch);
  getChar := Ord(ch)
end;

{ Ctrl+C: pas stops the program itself, so there is never a break to see }
function checkInt : integer;
begin
  checkInt := 0
end;

{ !160: no clock in pas }
function centiSeconds : integer;
begin
  centiSeconds := 0
end;

procedure progErr(e : integer); forward;
procedure testNum; forward;
procedure pDec; forward;
procedure getName; forward;
function loadText : integer; forward;
procedure doSv; forward;
procedure doDir; forward;
procedure ml(n : integer); forward;
procedure getLine(prompt : integer); forward;
function feedLine : integer; forward;
procedure callML; forward;
function remDiv : integer; forward;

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
procedure nextV; forward;
procedure nextV1; forward;
procedure doIF; forward;
procedure findLine; forward;
procedure syntaxErr; forward;
procedure ADD; forward;
procedure SUB; forward;
procedure flipSign(p : integer); forward;
procedure fixSigns; forward;
procedure MUL; forward;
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

procedure push;
begin
    mem[arith + ap] := Chr((v and 255));
    mem[arith + (ap + 1)] := Chr(hi(v));
    ap := ap + 2
end;

procedure skipSpaces;
begin
    while (Ord(mem[cursor]) = 32) do
      cursor := cursor + 1
end;

procedure testFail;
begin
    pc := (Ord(il[pc]) + (Ord(il[(pc + 1)]) * 256))
end;

procedure ilReturn;
begin
    pcPtr := pcPtr - 2;
    pc := rd(((ws + wsPc) + pcPtr))
end;

procedure testVar;
label 99;
var c : integer; n : integer;
begin
    skipSpaces;
    c := Ord(mem[cursor]);
    if ((c < 64) or (c > 90)) then
    begin
      testFail;
      goto 99;
    end;
    n := Ord(mem[cursor + 1]);
    if ((n >= 64) and (n < 90)) then
    begin
      testFail;
      goto 99;
    end;
    cursor := cursor + 1;
    mem[arith + ap] := Chr((c and 31));
    ap := ap + 1;
    pc := pc + 2;
99:
end;

procedure testStr;
label 1, 99;
var y : integer; ch : integer;
begin
    skipSpaces;
    y := 0;
    while true do
    begin
      ch := Ord(il[(pc + y)]);
      if (((ch and 127)) <> Ord(mem[cursor + y])) then
      begin
        pc := v;
        goto 99;
      end;
      y := y + 1;
      if ((ch and 128) <> 0) then
        goto 1;
    end;
    1:;
    cursor := cursor + y;
    pc := pc + y;
99:
end;

procedure ilExec;
var lo : integer; h : integer; v : integer;
begin
    while (quit = 0) do
    begin
      lo := Ord(il[pc]);
      h := Ord(il[(pc + 1)]);
      pc := pc + 2;
      v := ((((h and 31)) * 256) + lo);
      if (((h and 224)) = 0) then
        ml(v)
      else if ((h and 32) <> 0) then
        testStr(v)
      else if ((h and 128) <> 0) then
      begin
        if (pcPtr = pcStackSize) then
          progErr(eNEST)
        else
        begin
          wr(((ws + wsPc) + pcPtr), pc);
          pcPtr := pcPtr + 2;
          pc := v;
        end;
      end
      else
        pc := v;
    end
end;

procedure clear;
var x : integer;
begin
    x := 0;
    while (x < 54) do
    begin
      mem[vL + x] := Chr(0);
      x := x + 1;
    end;
    ap := 0;
    doPtr := 0;
    sbrPtr := 0;
    forPtr := 0;
    runMod := 0;
    pcPtr := 0
end;

procedure storeV;
var y : integer;
begin
    y := Ord(mem[arith + (ap - 3)]);
    mem[vL + y] := mem[arith + (ap - 2)];
    mem[vH + y] := mem[arith + (ap - 1)];
    ap := ap - 3
end;

procedure loadV;
var y : integer;
begin
    y := Ord(mem[arith + (ap - 1)]);
    mem[arith + (ap - 1)] := mem[vL + y];
    mem[arith + ap] := mem[vH + y];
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

procedure newProg;
begin
    resetCursor;
    mem[cursor] := Chr(255);
    top := cursor
end;

procedure oldProg;
label 99;
var y : integer;
begin
    resetCursor;
    y := (((Ord(mem[cursor + 2]) + 255)) and 255);
    if (Ord(mem[cursor + y]) <> 13) then
    begin
      progErr(eBAD);
      goto 99;
    end;
    mem[cursor] := Chr(0);
    regA := (-1);
    findLine;
    top := cursor;
99:
end;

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
    pokeCommon;
    poke((regC + 1), hi(regB));
    if (regC = 160) then
      timerBase := (centiSeconds - regB)
end;

procedure peekCommon;
begin
    regC := rd(((arith + ap) - 2));
    mem[arith + (ap - 2)] := Chr(peek(regC))
end;

procedure peekByte;
begin
    peekCommon;
    mem[arith + (ap - 1)] := Chr(0)
end;

procedure peekWord;
label 99;
begin
    peekCommon;
    if (regC = 160) then
    begin
      wr(((arith + ap) - 2), (centiSeconds - timerBase));
      goto 99;
    end;
    mem[arith + (ap - 1)] := Chr(peek((regC + 1)));
99:
end;
