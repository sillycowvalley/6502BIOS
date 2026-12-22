{ giblp: Gordon Henderson's GIBL (release 4) in Pascal, for the board's pas. A
  port of gibl.asm (Applets/GIBL/gibl.asm, his ca65 source in Hopper Assembly)
  that runs his IL: the same IL table, with each IL word naming a handler by
  its number where gibl.asm names its address, and one routine for each of his
  machine-code routines. Same output and errors as gibl where Pascal can
  (Applets/GIBL/Docs/GIBL.md).

  gibl is Copyright (c) 2023 by Gordon Henderson, distributed under a "Source
  Available" licence: Applets/GIBL/LICENSE. It is NOT Open source and must not
  be treated as such.

  The IL is in giblp1.inc and the routines in giblp2.inc onwards, included
  with $I: pas holds the file it reads whole, so each is kept under 6K. The
  overlays (giblp7.inc, giblp8.inc) are files beside giblp, giblp.001 to
  giblp.010: they go where it goes.

  GIBL's memory is one array, RAM: an address is an index in it (? and ! reach
  RAM only, the address taken modulo its size). RAM holds the workspace (the
  stacks, the variables, the input line) from 0, then the program from PAGE.

  giblp          the > prompt
  giblp NAME     types NAME in (NAME.bas if it has no dot), RUN, back to the
                 shell

  Not in Pascal: CALL is STMT ERROR (no machine code). }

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

  { the workspace, at RAM's start: his data that is not in zero page }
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
  maxLen = 120;
  pcStackSize = 28;
  memSize = 16384;      { RAM: the workspace and the program }
  memMask = 16383;

  { his error messages, after the IL in IL: the top bit set on each one's last
    character }
  errBase = 795;

  { The IL program (his il.s, as gibl.asm has it): two bytes an IL word, low
    first; the top three bits of the high byte are testBit ($20), jmpBit ($40)
    and callBit ($80); the rest is an offset in IL for an IL jump, call or
    test, or a handler's number for a machine-code call (ml). Then his error
    messages. In pieces of 255 bytes, a string's longest (one a line in
    giblp1.inc: pas has no way to continue a string on the next line). }
{$I giblp1.inc}

var
  ram : array [0..16383] of char;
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
  dname : string[64];   { DIR's entry }
  inFile, outFile : text;

{$I giblp2.inc}
{$I giblp3.inc}
{$I giblp4.inc}
{$I giblp5.inc}
{$I giblp6.inc}
{$I giblp7.inc}
{$I giblp8.inc}
begin
  Mem[$0644] := 0;                 { no break handler: Ctrl+C is GIBL's BRK }
  ilN := 0;
  ilLoad(il0);
  ilLoad(il1);
  ilLoad(il2);
  ilLoad(il3);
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
  if ParamCount > 0 then
  begin
    fname := ParamStr(1);
    if Pos('.', fname) = 0 then
      fname := fname + '.bas';
    if loadText = 0 then
    begin
      msg := 'FILE ERROR';
      putMsg;
      newLine;
      { ZP.LastError: Failed, said why (the shell says no more) }
      Mem[1] := 2;
      Halt
    end;
    feedRun := 1;
    feedExit := 1
  end
  else
  begin
    msg := 'GIBL: [v04]';
    putMsg;
    newLine
  end;
  pc := ilBegin;
  ilExec;
  Mem[1] := 0           { ZP.LastError: GIBL's own errors are not the shell's }
end.
