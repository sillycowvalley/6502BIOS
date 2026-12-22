{ giblp8.inc: part of giblp.pas (giblp.pas has the notes): the rest of the
  overlays }

{$S+}
{ typed at the prompt or in a file: a line in, out or changed }
overlay procedure editor;
var x : integer;

  procedure deleteLine;
  var b : integer; c : integer;
  begin
      b := cursor;
      c := (cursor + Ord(ram[cursor + 2]));
      while true do
      begin
        ram[b] := ram[c];
        if (Ord(ram[c]) = 255) then
          Break;
        b := b + 1;
        c := c + 1;
      end;
      top := b
  end;

  procedure insertNew(x : integer);
  var b : integer; c : integer; y : integer;
  begin
      b := top;
      c := (top + x);
      top := c;
      while true do
      begin
        ram[c] := ram[b];
        if (b = cursor) then
          Break;
        b := b - 1;
        c := c - 1;
      end;
      ram[cursor] := Chr(hi(line));
      ram[cursor + 1] := Chr((line and 255));
      ram[cursor + 2] := Chr(x);
      cursor := cursor + 3;
      y := 0;
      while (y <= (x - 4)) do
      begin
        ram[cursor + y] := ram[svCursor + y];
        y := y + 1;
      end
  end;

begin
    line := regA;
    x := 4;
    while (Ord(ram[svCursor + (x - 4)]) <> 13) do
      x := x + 1;
    if (x = 4) then
    begin
      if ((findlFlag and 128) <> 0) then
        Exit;
      deleteLine;
      Exit;
    end;
    if (((findlFlag and 128)) = 0) then
      deleteLine;
    insertNew(x)
end;

overlay procedure progErr;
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

{ the file name at the cursor into FNAME, ".bas" added to a name with no dot }
overlay procedure getName;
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

{ the file FNAME, to be typed in from the top of the program's block. 1 if it
  was. }
overlay function loadText;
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

overlay procedure doSv;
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
    regA := Ord(ram[cursor]) shl 8 + Ord(ram[cursor + 1]);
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

{ DIR: the current folder, one name a line (a folder's with '/') }
overlay procedure doDir;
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

{ an IL constant into IL }
overlay procedure ilLoad(var s : string);
var i : integer;
begin
  for i := 1 to Length(s) do
  begin
    il[ilN] := s[i];
    ilN := ilN + 1
  end
end;
{$S-}
