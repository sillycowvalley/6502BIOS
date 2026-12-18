{ giblp: Gordon Henderson's GIBL (release 4) in Pascal, for the board's pas. A port of
  gibl.asm (Applets/GIBL/gibl.asm, his ca65 source in Hopper Assembly) that runs his IL: the
  same IL table, with each IL word naming a handler by its number where gibl.asm names its
  address, and one routine for each of his machine-code routines. Same output and errors as
  gibl where Pascal can (Applets/GIBL/Docs/GIBL.md).

  gibl is Copyright (c) 2023 by Gordon Henderson, distributed under a "Source Available"
  licence: Applets/GIBL/LICENSE. It is NOT Open source and must not be treated as such.

  The routines are in giblp1.inc to giblp5.inc, included with $I: pas holds the file it reads
  whole, so each is kept under 8K.

  GIBL's memory is one array, RAM: an address is an index in it (? and ! reach RAM only, the
  address taken modulo its size). RAM holds the workspace (the stacks, the variables, the input
  line) from 0, then the program from PAGE.

  giblp          the > prompt
  giblp NAME     types NAME in (NAME.bas if it has no dot), RUN, back to the shell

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

  errBase = 795;   { his error messages, after the IL in IL: the top bit set on each one's last character }

  { The IL program (his il.s, as gibl.asm has it): two bytes an IL word,
    low first; the top three bits of the high byte are testBit ($20), jmpBit ($40) and callBit
    ($80); the rest is an offset in IL for an IL jump, call or test, or a handler's number for a
    machine-code call (ml). Then his error messages. In pieces of 255 bytes, a string's
    longest. }
  il0 : string[255] = #1#0#2#0#3#0#4#0#13' '#141#6'@'#5#0#27#0#6#0#7#0#8#0#9#0#6'@g LIS'#212#10#0#11#0#4'@4 CLEA'#210#12#0#1#0#13#0'= NE'#215#2#0#13#0'F OL'#196#14#0#13#0'O DI'#210#15#0#13#0'[ L'#196#16#0#17#0#12#0#13#0'p S'#214#16#0#18#0#12#0#13#0#39' RU'#206#1#0#19#0'u LE'#212#20#0#132#0'+"'#189'-'#130#21#0#12#0#13#0#148' '#191#184#130'+"'#189'-'#130#22#0#12#0#13#0#164' '#161#184#130'+"'#189'-'#130#23#0#12#0#13#0#182' I'#198'-'#130#176' THE'#206#7#0#24#0'p@'#201' UNTI'#204#25#0'-'#130#12#0#7#0#26#0#13#0#213' D'#207#25#0#12#0#27#0#13#0#246' G'#207#227' T'#207'-'#130#12#0#238'@+"SU'#194'-'#130#12#0#28#0#7#0#8#0#29#0#13#0#4'!RETUR'#206#12;
  il1 : string[255] = #0#30#0#13#0#28'!NEX'#212#25#0#20#0'+'#2#12#0#31#0'W'#130#7#0' '#0#13#0'F!FO'#210#25#0#20#0'+'#2'+"'#189'-'#130'+"T'#207'-'#130'<!STE'#208'-'#130'>A!'#0#12#0'"'#0#21#0#13#0'X!RN'#196'+"'#189'-'#130#12#0#7#0'#'#0#13#0't!'#164#184#130'+"'#189'i!'#162#7#0'$'#0'pA+"'#164#184#130'%'#0#12#0#13#0#176'!P'#210'}!IN'#212#132'!'#162'&'#0#160'A'#143'!'#164#184#130#7#0#39#0#160'A'#154'!'#254'-'#130#7#0'('#0#160'A-'#130#7#0')'#0#165'!'#172'}A'#170'!'#187#172'A'#3#0#12#0#13#0#196'!VD'#213'-'#130#7#0'*'#0#192'!'#172#181'A'#12#0#13#0#247'!INPU'#212#25#0#20#0#228#1#6#0#4#0#218'!'#141#211'A-'#130#21#0'+'#0#12#0#13#0'+"'#164#184#130#6#0#4#0#7#0','#0'+'#0#12#0#13#0#0'"EN'#196#12#0;
  il2 : string[255] = '-'#0#16'"CAL'#204#184#130#7#0'.'#0#12#0#13#0#25'"RE'#205'/'#0#13#0'+"C'#200#16#0'0'#0#12#0#13#0#14#0#19#0'p@1'#0'Y'#130'6"'#189'Y'#130'2'#0'K"'#188'@"'#189'Y'#130'3'#0'G"'#190'Y'#130'4'#0'Y'#130'5'#0#142'"'#190'U"'#189'Y'#130'6'#0'Y'#130'7'#0'b"'#173#144#130'8'#0'gBe"'#171#144#130'p"'#171#144#130'9'#0'gBy"'#173#144#130':'#0'gB'#131'"O'#210#144#130';'#0'gB'#142'"EO'#210#144#130'<'#0'gB='#0#184#130#155'"'#170#184#130'>'#0#146'B'#164'"'#175#184#130'?'#0#146'B'#173'"'#165#184#130'@'#0#146'B'#142'"AN'#196#184#130'A'#0#146'B'#20#0#192#2'B'#0'='#0#5#0#198#2'='#0#205'"'#166'C'#0'='#0#215'"'#168'-'#130'+"'#169'='#0#224'"'#191#184#130'D'#0'='#0#233'"'#161#184#130'E'#0'='#0#244'"NO'#212#184#130'F'#0'='#0#253'"GE'#212'G'#0'='#0;
  il3 : string[86] = #6'#TO'#208'H'#0'='#0#16'#PAG'#197'I'#0'='#0#25'#RN'#196'J'#0'='#0'+BSTM'#212'CHA'#210'SNT'#216'VAL'#213'EN'#196'NOG'#207'RTR'#206'NES'#212'NEX'#212'FO'#210'DIV'#176'BR'#203'UNT'#204'BA'#196'FIL'#197;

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

{$I giblp1.inc}
{$I giblp2.inc}
{$I giblp3.inc}
{$I giblp4.inc}
{$I giblp5.inc}
begin
  Mem[$0644] := 0;                     { no break handler: Ctrl+C is GIBL's BRK }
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
      Mem[1] := 2;                     { ZP.LastError: Failed, said why (the shell says no more) }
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
  Mem[1] := 0                          { ZP.LastError: GIBL's own errors are not the shell's }
end.
