{ giblp4.inc: part of giblp.pas (giblp.pas has the notes) }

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
