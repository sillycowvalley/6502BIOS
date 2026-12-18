{ giblp: Gordon Henderson's GIBL (release 4) in Pascal, for the board's pas. A port of
  gibl.asm (Applets/GIBL/gibl.asm, his ca65 source in Hopper Assembly) that runs his IL: the
  same IL table, with each IL word naming a handler by its number where gibl.asm names its
  address, and one routine for each of his machine-code routines. Same output and errors as
  gibl where Pascal can (Applets/GIBL/Docs/GIBL.md).

  gibl is Copyright (c) 2023 by Gordon Henderson, distributed under a "Source Available"
  licence: Applets/GIBL/LICENSE. It is NOT Open source and must not be treated as such.

  GIBL's memory is one array, MEM: an address is an index in it (? and ! reach MEM only, the
  address taken modulo its size). MEM holds the workspace (the stacks, the variables, the input
  line) from 0, then the program from PAGE.

  Not in Pascal yet (pas has no way to do these):
    - CALL is STMT ERROR (no machine code).
    - DIR lists nothing (no folder listing).
    - !160, the timer, reads 0 (no clock).
    - Ctrl+C stops giblp (pas's own break), not BRK AT; Ctrl+D does not leave (pas's line
      input ignores it): Ctrl+C is the way back to the shell.
    - Lines are typed with pas's line input (79 characters); GET reads from that line.
    - giblp takes no file name (no arguments): CH name loads and runs one.
    - LD, SV or CH of a file that cannot be opened stops giblp (pas stops on a file error). }

program giblp;

{$V-}

const
  { error codes (error.h) }
  eSTMT = 0;
  eCHAR = 1;
  eSNTX = 2;
  eVALU = 3;
  eEND  = 4;
  eNOGO = 5;
  eRTRN = 6;
  eNEST = 7;
  eNEXT = 8;
  eFOR  = 9;
  eDIV0 = 10;
  eBRK  = 11;
  eUNTL = 12;
  eBAD  = 13;
  eFILE = 14;

  { the IL program's entries (offsets in IL) }
  ilBegin = 0;
  ilStart = 4;
  ilStatement = 112;

  { the workspace, at MEM's start: his data that is not in zero page }
  wsArith = 0;          { the arithmetic stack (his 26 bytes; 64 here) }
  wsPc = 64;            { the IL call stack: 14 words }
  wsSbr = 92;           { GOSUB: 8 words }
  wsDo = 108;           { DO: 8 words }
  wsFor = 124;          { FOR: 8 x 7 bytes }
  wsVarL = 180;         { the variables @ to Z: 27 low bytes, then 27 high }
  wsVarH = 207;
  wsLine = 234;         { the input line (maxLen) }
  wsDigits = 418;       { pDec's digits (his were on the 6502 stack) }
  wsSize = 560;
  maxLen = 80;
  pcStackSize = 28;
  memSize = 16384;      { MEM: the workspace and the program }
  memMask = 16383;

  errBase = 795;   { his error messages, after the IL in IL: the top bit set on each one's last character }

  { The IL program (his il.s, as gibl.asm has it): two bytes an IL word,
    low first; the top three bits of the high byte are testBit ($20), jmpBit ($40) and callBit
    ($80); the rest is an offset in IL for an IL jump, call or test, or a handler's number for a
    machine-code call (ml). Then his error messages. In pieces of 36 bytes: asm takes a line
    of 255 characters, and pas writes each typed constant on one line. }
  il0 : string[36] = #1#0#2#0#3#0#4#0#13' '#141#6'@'#5#0#27#0#6#0#7#0#8#0#9#0#6'@g LIS'#212#10#0#11;
  il1 : string[36] = #0#4'@4 CLEA'#210#12#0#1#0#13#0'= NE'#215#2#0#13#0'F OL'#196#14#0#13#0'O ';
  il2 : string[36] = 'DI'#210#15#0#13#0'[ L'#196#16#0#17#0#12#0#13#0'p S'#214#16#0#18#0#12#0#13#0#39' RU'#206;
  il3 : string[36] = #1#0#19#0'u LE'#212#20#0#132#0'+"'#189'-'#130#21#0#12#0#13#0#148' '#191#184#130'+"'#189'-'#130#22#0;
  il4 : string[36] = #12#0#13#0#164' '#161#184#130'+"'#189'-'#130#23#0#12#0#13#0#182' I'#198'-'#130#176' THE'#206#7#0#24#0;
  il5 : string[36] = 'p@'#201' UNTI'#204#25#0'-'#130#12#0#7#0#26#0#13#0#213' D'#207#25#0#12#0#27#0#13#0#246' G';
  il6 : string[36] = #207#227' T'#207'-'#130#12#0#238'@+"SU'#194'-'#130#12#0#28#0#7#0#8#0#29#0#13#0#4'!RETU';
  il7 : string[36] = 'R'#206#12#0#30#0#13#0#28'!NEX'#212#25#0#20#0'+'#2#12#0#31#0'W'#130#7#0' '#0#13#0'F!FO';
  il8 : string[36] = #210#25#0#20#0'+'#2'+"'#189'-'#130'+"T'#207'-'#130'<!STE'#208'-'#130'>A!'#0#12#0'"'#0#21#0;
  il9 : string[36] = #13#0'X!RN'#196'+"'#189'-'#130#12#0#7#0'#'#0#13#0't!'#164#184#130'+"'#189'i!'#162#7#0'$'#0'p';
  il10 : string[36] = 'A+"'#164#184#130'%'#0#12#0#13#0#176'!P'#210'}!IN'#212#132'!'#162'&'#0#160'A'#143'!'#164#184#130#7#0#39;
  il11 : string[36] = #0#160'A'#154'!'#254'-'#130#7#0'('#0#160'A-'#130#7#0')'#0#165'!'#172'}A'#170'!'#187#172'A'#3#0#12#0#13#0;
  il12 : string[36] = #196'!VD'#213'-'#130#7#0'*'#0#192'!'#172#181'A'#12#0#13#0#247'!INPU'#212#25#0#20#0#228#1#6#0#4;
  il13 : string[36] = #0#218'!'#141#211'A-'#130#21#0'+'#0#12#0#13#0'+"'#164#184#130#6#0#4#0#7#0','#0'+'#0#12#0#13#0#0;
  il14 : string[36] = '"EN'#196#12#0'-'#0#16'"CAL'#204#184#130#7#0'.'#0#12#0#13#0#25'"RE'#205'/'#0#13#0'+"C';
  il15 : string[36] = #200#16#0'0'#0#12#0#13#0#14#0#19#0'p@1'#0'Y'#130'6"'#189'Y'#130'2'#0'K"'#188'@"'#189'Y'#130'3'#0;
  il16 : string[36] = 'G"'#190'Y'#130'4'#0'Y'#130'5'#0#142'"'#190'U"'#189'Y'#130'6'#0'Y'#130'7'#0'b"'#173#144#130'8'#0'gBe"';
  il17 : string[36] = #171#144#130'p"'#171#144#130'9'#0'gBy"'#173#144#130':'#0'gB'#131'"O'#210#144#130';'#0'gB'#142'"EO'#210;
  il18 : string[36] = #144#130'<'#0'gB='#0#184#130#155'"'#170#184#130'>'#0#146'B'#164'"'#175#184#130'?'#0#146'B'#173'"'#165#184#130'@'#0#146;
  il19 : string[36] = 'B'#142'"AN'#196#184#130'A'#0#146'B'#20#0#192#2'B'#0'='#0#5#0#198#2'='#0#205'"'#166'C'#0'='#0#215'"'#168;
  il20 : string[36] = '-'#130'+"'#169'='#0#224'"'#191#184#130'D'#0'='#0#233'"'#161#184#130'E'#0'='#0#244'"NO'#212#184#130'F'#0'='#0;
  il21 : string[36] = #253'"GE'#212'G'#0'='#0#6'#TO'#208'H'#0'='#0#16'#PAG'#197'I'#0'='#0#25'#RN'#196'J'#0'=';
  il22 : string[36] = #0'+BSTM'#212'CHA'#210'SNT'#216'VAL'#213'EN'#196'NOG'#207'RTR'#206'NES'#212'NE';
  il23 : string[23] = 'X'#212'FO'#210'DIV'#176'BR'#203'UNT'#204'BA'#196'FIL'#197;

var
  mem : array [0..16383] of char;
  il : array [0..850] of char;
  ilN : integer;
  ws, arith, vL, vH, lineInput : integer;
  pc : integer;         { the IL program counter: an offset in IL }
  ap : integer;         { arithPtr }
  pcPtr, sbrPtr, doPtr, forPtr : integer;
  line : integer;       { the current line number (his hiLine, loLine) }
  runMod, findlFlag : integer;
  num : integer;
  cursor, svCursor : integer;
  regA, regB, regC : integer;
  page : integer;       { PAGE: where the program starts }
  top : integer;        { TOP: the program's end marker ($FF) }
  memEnd : integer;     { one past the program's block }
  rndX, rndY : integer;
  quit, feeding, feedRun, feedExit, saving : integer;
  feedPtr : integer;
  timerBase : integer;
  quot, rem : integer;  { remDiv's quotient and remainder }
  msg : string[40];
  fname : string[64];
  inFile, outFile : text;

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

{ testNum: a number onto the stack (VALU if it grows past 15 bits, as he checks it) }
procedure testNum;
label 1, 99;
var r, orig, c : integer;
begin
  skipSpaces;
  c := Ord(mem[cursor]);
  if (c < 48) or (c > 57) then
  begin
    testFail;
    goto 99
  end;
  r := 0;
  while true do
  begin
    orig := r;
    r := r * 2;
    if r < 0 then goto 1;
    r := r * 2;
    if r < 0 then goto 1;
    r := r + orig;
    if r < 0 then goto 1;
    r := r * 2;
    if r < 0 then goto 1;
    if (r and 255) + (c and 15) > 255 then
    begin
      r := r + (c and 15);
      if r < 0 then goto 1
    end
    else
      r := r + (c and 15);
    cursor := cursor + 1;
    c := Ord(mem[cursor]);
    if (c < 48) or (c > 57) then
    begin
      push(r);
      pc := pc + 2;
      goto 99
    end
  end;
1:
  progErr(eVALU);
99:
end;

{ pDec: regA in decimal, padded to @ + 1 characters (his width) }
procedure pDec;
label 1;
var u, q, n, k, d : integer;
begin
  u := regA;
  if regA < 0 then
  begin
    u := -u;
    putChar(45)
  end;
  num := Ord(mem[vL]) and 127;
  d := ws + wsDigits;
  n := 0;
  while true do
  begin
    q := ((u shr 1) and 32767) div 5;       { u div 10, u unsigned }
    mem[d + n] := Chr(48 + (u - q * 10));
    n := n + 1;
    num := num - 1;
    u := q;
    if u = 0 then goto 1
  end;
1:
  while num >= 0 do
  begin
    mem[d + n] := ' ';
    n := n + 1;
    num := num - 1
  end;
  for k := n - 1 downto 0 do
    putChar(Ord(mem[d + k]))
end;

{ the next line of a file being typed in; 0 at its end (then RUN, or the keyboard) }
function feedLine;
label 1, 99;
var n, c : integer;
begin
  n := 0;
  while true do
  begin
    if feedPtr >= memEnd then
    begin
      if n <> 0 then goto 1;
      feeding := 0;
      feedLine := 0;
      if feedRun = 0 then goto 99;
      feedRun := 0;
      if feedExit <> 0 then
        feedExit := 2;
      mem[lineInput] := 'R';
      mem[lineInput + 1] := 'U';
      mem[lineInput + 2] := 'N';
      mem[lineInput + 3] := Chr(13);
      feedLine := 1;
      goto 99
    end;
    c := Ord(mem[feedPtr]);
    feedPtr := feedPtr + 1;
    if c = 10 then goto 1;
    if c = 13 then
    begin
      if feedPtr < memEnd then
        if Ord(mem[feedPtr]) = 10 then
          feedPtr := feedPtr + 1;
      goto 1
    end;
    if (c >= 32) and (c < 127) and (n <> maxLen - 1) then
    begin
      mem[lineInput + n] := Chr(c);
      n := n + 1
    end
  end;
1:
  mem[lineInput + n] := Chr(13);
  feedLine := 1;
99:
end;

{ a line at lineInput, CR terminated: pas's line input (echo, backspace) }
procedure getLine;
label 99;
var n : integer;
    ch : char;
begin
  if feeding <> 0 then
  begin
    if feedLine <> 0 then goto 99
  end
  else if (feedExit = 2) and (runMod = 0) then
  begin
    quit := 1;
    goto 99
  end;
  putChar(prompt);
  {HOSTEOF}
  n := 0;
  while not Eoln do
  begin
    Read(ch);
    if n < maxLen - 1 then
    begin
      mem[lineInput + n] := ch;
      n := n + 1
    end
  end;
  ReadLn;
  mem[lineInput + n] := Chr(13);
  {HOSTECHO}
99:
end;

{ the file name at the cursor into FNAME, ".bas" added to a name with no dot }
procedure getName;
label 1, 99;
var k, dot, c : integer;
begin
  skipSpaces;
  fname := '';
  k := 0;
  dot := 0;
  while true do
  begin
    c := Ord(mem[cursor]);
    if (c = 32) or (c = 58) or (c = 13) then goto 1;
    if k = 63 then
    begin
      progErr(eSNTX);
      goto 99
    end;
    if c = 46 then dot := 1;
    fname := fname + Chr(c);
    k := k + 1;
    cursor := cursor + 1
  end;
1:
  if (k = 0) or ((dot = 0) and (k > 59)) then
  begin
    progErr(eSNTX);
    goto 99
  end;
  if dot = 0 then
    fname := fname + '.bas';
99:
end;

{ the file FNAME, to be typed in from the top of the program's block. 1 if it was. }
function loadText;
label 1, 99;
var p, q, n, c : integer;
    ch : char;
begin
  loadText := 0;
  Assign(inFile, fname);
  Reset(inFile);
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
      goto 99
    end;
    mem[p + n] := Chr(c);
    n := n + 1
  end;
  Close(inFile);
  feedPtr := memEnd - n;
  q := memEnd;
  while n > 0 do
  begin
    n := n - 1;
    q := q - 1;
    mem[q] := mem[p + n]
  end;
  feeding := 1;
  loadText := 1;
99:
end;

procedure doSv;
var c, y, width : integer;
begin
  Assign(outFile, fname);
  Rewrite(outFile);
  c := cursor;
  width := Ord(mem[vL]);
  mem[vL] := Chr(0);
  saving := 1;
  resetCursor;
  while (Ord(mem[cursor]) and 128) = 0 do
  begin
    regA := Ord(mem[cursor]) * 256 + Ord(mem[cursor + 1]);
    pDec;
    y := 3;
    while Ord(mem[cursor + y]) <> 13 do
    begin
      putChar(Ord(mem[cursor + y]));
      y := y + 1
    end;
    newLine;
    cursor := cursor + y + 1
  end;
  saving := 0;
  mem[vL] := Chr(width);
  cursor := c;
  Close(outFile)
end;

{ DIR: pas cannot list a folder }
procedure doDir;
begin
end;

{ the handlers by number, as the IL names them }
procedure ml;
begin
    if n <= 37 then
    begin
      if n <= 18 then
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
          if n <= 13 then
          begin
            if n <= 11 then
              if n = 10 then resetCursor else listProg
            else
              if n = 12 then stmtDone else stmtNext
          end
          else
          begin
            if n <= 15 then
              if n = 14 then oldProg else doDir
            else
            begin
              if n <= 16 then
                getName
              else
                if n = 17 then doLd else doSv
            end
          end
        end
      end
      else
      begin
        if n <= 27 then
        begin
          if n <= 22 then
          begin
            if n <= 20 then
              if n = 19 then progStart else testVar
            else
              if n = 21 then storeV else pokeByte
          end
          else
          begin
            if n <= 24 then
              if n = 23 then pokeWord else doIF
            else
            begin
              if n <= 25 then
                runMode
              else
                if n = 26 then untilOp else saveDo
            end
          end
        end
        else
        begin
          if n <= 32 then
          begin
            if n <= 29 then
              if n = 28 then saveSub else doGoto
            else
            begin
              if n <= 30 then
                returnSub
              else
                if n = 31 then nextV else nextV1
            end
          end
          else
          begin
            if n <= 34 then
              if n = 33 then push1 else saveFor
            else
            begin
              if n <= 35 then
                seedRnd
              else
                if n = 36 then putString else moveString
            end
          end
        end
      end
    end
    else
    begin
      if n <= 55 then
      begin
        if n <= 46 then
        begin
          if n <= 41 then
          begin
            if n <= 39 then
              if n = 38 then pStringP else pStringV
            else
              if n = 40 then pHex else pDec
          end
          else
          begin
            if n <= 43 then
              if n = 42 then vdu else restoreCursor
            else
            begin
              if n <= 44 then
                iString
              else
                if n = 45 then progFin else callML
            end
          end
        end
        else
        begin
          if n <= 50 then
          begin
            if n <= 48 then
              if n = 47 then comment else doCh
            else
              if n = 49 then syntaxErr else EQ
          end
          else
          begin
            if n <= 52 then
              if n = 51 then LEQ else NEQ
            else
            begin
              if n <= 53 then
                LSS
              else
                if n = 54 then GEQ else GTR
            end
          end
        end
      end
      else
      begin
        if n <= 64 then
        begin
          if n <= 59 then
          begin
            if n <= 57 then
              if n = 56 then NEG else ADD
            else
              if n = 58 then SUB else orOP
          end
          else
          begin
            if n <= 61 then
              if n = 60 then eorOP else ilReturn
            else
            begin
              if n <= 62 then
                MUL
              else
                if n = 63 then divOp else modOp
            end
          end
        end
        else
        begin
          if n <= 69 then
          begin
            if n <= 66 then
              if n = 65 then andOP else loadV
            else
            begin
              if n <= 67 then
                getHex
              else
                if n = 68 then peekByte else peekWord
            end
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
      end
    end
end;

{ an IL constant into IL }
procedure ilLoad(var s : string);
var i : integer;
begin
  for i := 1 to Length(s) do
  begin
    il[ilN] := s[i];
    ilN := ilN + 1
  end
end;

begin
  ilN := 0;
  ilLoad(il0);
  ilLoad(il1);
  ilLoad(il2);
  ilLoad(il3);
  ilLoad(il4);
  ilLoad(il5);
  ilLoad(il6);
  ilLoad(il7);
  ilLoad(il8);
  ilLoad(il9);
  ilLoad(il10);
  ilLoad(il11);
  ilLoad(il12);
  ilLoad(il13);
  ilLoad(il14);
  ilLoad(il15);
  ilLoad(il16);
  ilLoad(il17);
  ilLoad(il18);
  ilLoad(il19);
  ilLoad(il20);
  ilLoad(il21);
  ilLoad(il22);
  ilLoad(il23);
  ws := 0;
  arith := ws + wsArith;
  vL := ws + wsVarL;
  vH := ws + wsVarH;
  lineInput := ws + wsLine;
  page := wsSize;
  memEnd := memSize;
  top := page;
  quit := 0;
  feeding := 0;
  feedRun := 0;
  feedExit := 0;
  saving := 0;
  timerBase := 0;
  rndX := 0;
  rndY := 0;
  msg := 'GIBL: [v04]';
  putMsg;
  newLine;
  pc := ilBegin;
  ilExec
end.
