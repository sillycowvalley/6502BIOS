program Files;  { text files: PasTests.TextFiles }
type Alfa = packed array [1..5] of char;
var
  f, g : text;
  i, n, sum, lines : integer;
  c : char;
  name : string[20];
  w : Alfa;
begin
  Assign(f, 'nums.txt');
  Rewrite(f);
  for i := 1 to 5 do WriteLn(f, i * 10:4, ' ', Chr(Ord('a') + i));
  Write(f, -7, '|', 'end':5, '|', TRUE);
  Close(f);
  name := 'nums.txt';
  Assign(g, name);
  Reset(g);
  sum := 0;
  lines := 0;
  while not Eof(g) do
  begin
    Read(g, n, c, c);
    sum := sum + n;
    Write(c);
    ReadLn(g);
    lines := lines + 1
  end;
  Close(g);
  WriteLn(' ', sum, ' ', lines);
  Reset(g);
  n := 0;
  while not Eof(g) do
  begin
    if Eoln(g) then begin n := n + 1; ReadLn(g) end
    else Read(g, c)
  end;
  Close(g);
  WriteLn(n);
  w := 'hello';
  Assign(f, 'w.txt');
  Rewrite(f);
  for i := 1 to 60 do WriteLn(f, w, i:3);
  Close(f);
  Reset(f);
  n := 0;
  while not Eof(f) do begin ReadLn(f); n := n + 1 end;
  WriteLn(n, ' ', w:7, '|', w)
end.
