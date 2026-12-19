{ giblp8.inc: part of giblp.pas (giblp.pas has the notes) }

procedure ml;
begin
  if n <= 19 then
    ml0(n)
  else if n <= 38 then
    ml1(n)
  else if n <= 57 then
    ml2(n)
  else
    ml3(n)
end;

{$S+}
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

{$S+}
{ port: after ESC, the rest of an escape sequence (an arrow key, Delete):
  ESC [ ... final or ESC O final, the final character 64 or above. Left out,
  as int does. }
procedure skipEscape;
var c : integer;
begin
  c := getChar;
  if (c = 91) or (c = 79) then
    repeat
      c := getChar
    until c >= 64
end;

{ port: the line at lineInput in upper case, as int takes it, but for text in
  quotes and the file name after LD, SV or CH (names keep their case). mode: 0
  folding, 1 in quotes, 2 in a file name (to a colon). }
procedure foldLine;
var y, c, mode, w : integer;
begin
  mode := 0;
  y := lineInput;
  c := Ord(ram[y]);
  while c <> 13 do
  begin
    if mode = 1 then
    begin
      if c = 34 then mode := 0
    end
    else if mode = 2 then
    begin
      if c = 58 then mode := 0
    end
    else if c = 34 then
      mode := 1
    else if (c >= 97) and (c <= 122) then
      ram[y] := Chr(c - 32)
    else if (c = 32) and (y >= lineInput + 2) then
    begin
      w := Ord(ram[y - 3]);
      if (y = lineInput + 2) or (w < 65) or (w > 90) then
      begin
        w := Ord(ram[y - 2]) * 256 + Ord(ram[y - 1]);
        if (w = 19524) or (w = 21334) or (w = 17224) then
          mode := 2
      end
    end;
    y := y + 1;
    c := Ord(ram[y])
  end
end;
{$S-}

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
      else if (c = 27) then
        skipEscape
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
