{ giblp4.inc: part of giblp.pas (giblp.pas has the notes) }

procedure nextV;
var f, y : integer;
begin
  if forPtr = 0 then
  begin
    progErr(eNEXT);
    Exit
  end;
  f := ws + wsFor + forPtr - 7;
  y := Ord(ram[arith + ap - 1]);
  if y <> Ord(ram[f]) then
  begin
    progErr(eFOR);
    Exit
  end;
  ap := ap - 1;
  nextStep(f, y)
end;

{ CALL: Pascal cannot run machine code }
procedure callML;
begin
  progErr(eSTMT)
end;

{$S+}  { small code for what runs seldom (errors, files, DIR), so that giblp fits a BIOS file }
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

{$S-}
{ testNum: a number onto the stack (VALU if it grows past 15 bits, as he checks it) }
procedure testNum;
var r, orig, c : integer;
begin
  skipSpaces;
  c := Ord(ram[cursor]);
  if (c < 48) or (c > 57) then
  begin
    testFail;
    Exit
  end;
  r := 0;
  while true do
  begin
    orig := r;
    r := r * 2;
    if r < 0 then Break;
    r := r * 2;
    if r < 0 then Break;
    r := r + orig;
    if r < 0 then Break;
    r := r * 2;
    if r < 0 then Break;
    if (r and 255) + (c and 15) > 255 then
    begin
      r := r + (c and 15);
      if r < 0 then Break
    end
    else
      r := r + (c and 15);
    cursor := cursor + 1;
    c := Ord(ram[cursor]);
    if (c < 48) or (c > 57) then
    begin
      push(r);
      pc := pc + 2;
      Exit
    end
  end;
  progErr(eVALU)
end;

{ pDec: regA in decimal, padded to @ + 1 characters (his width) }
procedure pDec;
var u, q, n, k, d : integer;
begin
  u := regA;
  if regA < 0 then
  begin
    u := -u;
    putChar(45)
  end;
  num := Ord(ram[vL]) and 127;
  d := ws + wsDigits;
  n := 0;
  repeat
    q := ((u shr 1) and 32767) div 5;       { u div 10, u unsigned }
    ram[d + n] := Chr(48 + (u - q * 10));
    n := n + 1;
    num := num - 1;
    u := q
  until u = 0;
  while num >= 0 do
  begin
    ram[d + n] := ' ';
    n := n + 1;
    num := num - 1
  end;
  for k := n - 1 downto 0 do
    putChar(Ord(ram[d + k]))
end;

{$S+}
{ the next line of a file being typed in; 0 at its end (then RUN, or the keyboard) }
function feedLine;
var n, c : integer;
begin
  n := 0;
  feedLine := 1;
  while true do
  begin
    if feedPtr >= memEnd then
    begin
      if n <> 0 then Break;
      feeding := 0;
      feedLine := 0;
      if feedRun = 0 then Exit;
      feedRun := 0;
      if feedExit <> 0 then
        feedExit := 2;
      ram[lineInput] := 'R';
      ram[lineInput + 1] := 'U';
      ram[lineInput + 2] := 'N';
      ram[lineInput + 3] := Chr(13);
      feedLine := 1;
      Exit
    end;
    c := Ord(ram[feedPtr]);
    feedPtr := feedPtr + 1;
    if c = 10 then Break;
    if c = 13 then
    begin
      if feedPtr < memEnd then
        if Ord(ram[feedPtr]) = 10 then
          feedPtr := feedPtr + 1;
      Break
    end;
    if (c >= 32) and (c < 127) and (n <> maxLen - 1) then
    begin
      ram[lineInput + n] := Chr(c);
      n := n + 1
    end
  end;
  ram[lineInput + n] := Chr(13)
end;

{ the file name at the cursor into FNAME, ".bas" added to a name with no dot }
procedure getName;
var k, dot, c : integer;
begin
  skipSpaces;
  fname := '';
  k := 0;
  dot := 0;
  while true do
  begin
    c := Ord(ram[cursor]);
    if (c = 32) or (c = 58) or (c = 13) then Break;
    if k = 63 then
    begin
      progErr(eSNTX);
      Exit
    end;
    if c = 46 then dot := 1;
    fname := fname + Chr(c);
    k := k + 1;
    cursor := cursor + 1
  end;
  if (k = 0) or ((dot = 0) and (k > 59)) then
  begin
    progErr(eSNTX);
    Exit
  end;
  if dot = 0 then
    fname := fname + '.bas'
end;

{ the file FNAME, to be typed in from the top of the program's block. 1 if it was. }
function loadText;
var p, q, n, c : integer;
    ch : char;
begin
  loadText := 0;
  Assign(inFile, fname);
  {$I-}
  Reset(inFile);
  {$I+}
  if IOResult <> 0 then Exit;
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
      Exit
    end;
    ram[p + n] := Chr(c);
    n := n + 1
  end;
  Close(inFile);
  feedPtr := memEnd - n;
  q := memEnd;
  while n > 0 do
  begin
    n := n - 1;
    q := q - 1;
    ram[q] := ram[p + n]
  end;
  feeding := 1;
  loadText := 1
end;

procedure doSv;
var c, y, width : integer;
begin
  Assign(outFile, fname);
  {$I-}
  Rewrite(outFile);
  {$I+}
  if IOResult <> 0 then
  begin
    progErr(eFILE);
    Exit
  end;
  c := cursor;
  width := Ord(ram[vL]);
  ram[vL] := Chr(0);
  saving := 1;
  resetCursor;
  while (Ord(ram[cursor]) and 128) = 0 do
  begin
    regA := Ord(ram[cursor]) * 256 + Ord(ram[cursor + 1]);
    pDec;
    y := 3;
    while Ord(ram[cursor + y]) <> 13 do
    begin
      putChar(Ord(ram[cursor + y]));
      y := y + 1
    end;
    newLine;
    cursor := cursor + y + 1
  end;
  saving := 0;
  ram[vL] := Chr(width);
  cursor := c;
  {$I-}
  Close(outFile);
  {$I+}
  if IOResult <> 0 then progErr(eFILE)
end;

{ Ctrl+C: the BIOS's break (Mem[$0644] is 0, so pas leaves it to giblp). 1 (after BRK ERROR)
  if there was one. }
function checkInt;
begin
  checkInt := 0;
  if IsBreak then
  begin
    progErr(eBRK);
    checkInt := 1
  end
end;

{ DIR: the current folder, one name a line (a folder's with '/') }
procedure doDir;
var n, i : integer;
begin
  n := 0;
  dname := DirEntry('', n);
  while dname <> '' do
  begin
    for i := 1 to Length(dname) do
      putChar(Ord(dname[i]));
    newLine;
    n := n + 1;
    dname := DirEntry('', n)
  end
end;

{$S-}
{ the handlers by number, as the IL names them: in four, so that each is a small method for asm }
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
