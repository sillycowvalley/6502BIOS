program Strings;  { strings: PasTests.Strings checks what it prints }
const
  Hello = 'Hello';
  Fixed : string[8] = 'abc';
var
  s, t : string;
  u : string[5];
  c : char;
  i, n, gk : integer;

procedure Shout(var x : string);

begin
  for gk := 1 to Length(x) do
    if (x[gk] >= 'a') and (x[gk] <= 'z') then x[gk] := Chr(Ord(x[gk]) - 32)
end;

procedure Wrap(var x : string);
begin
  x := '[' + x + ']'
end;

begin
  s := Hello;
  t := s + ', world';
  WriteLn(t, ' ', Length(t));
  u := t;
  WriteLn(u, '|', Length(u));
  WriteLn(Copy(t, 8, 5), '|', Copy(t, 1, 3) + Copy(t, 10, 99));
  WriteLn(Pos('wor', t), ' ', Pos('x', t), ' ', Pos(',', t), ' ', Pos('', t));
  c := t[2];
  t[1] := 'J';
  WriteLn(c, t);
  Shout(t);
  WriteLn(t);
  Wrap(s);
  WriteLn(s);
  WriteLn(Concat(Hello, ' ', 'there', '!'));
  if s = '[Hello]' then WriteLn('equal');
  if s <> Hello then WriteLn('differ');
  if 'abc' < 'abd' then WriteLn('less');
  if 'abc' > 'ab' then WriteLn('greater');
  if Hello <= 'Hello' then WriteLn('le');
  if not ('b' >= 'c') then WriteLn('ge false');
  WriteLn(Fixed, Length(Fixed), Fixed[3]);
  Fixed := 'xyz123456789';
  WriteLn(Fixed);
  s := '';
  for i := 1 to 5 do s := s + Chr(Ord('0') + i);
  WriteLn(s, ':', s:8, ':');
  n := 0;
  s := 'a,b,,c';
  for i := 1 to Length(s) do
    if s[i] = ',' then n := n + 1;
  WriteLn(n)
end.
