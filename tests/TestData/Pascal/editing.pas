program Editing;
{ Insert, Delete, Str and Val }
type name = string[8];
var s : string[20]; f : name; l : longint; i, e : integer; r : array[0..3] of integer; c : char;
procedure Up(var x : name);
var k : integer;
begin
  for k := 1 to Length(x) do x[k] := UpCase(x[k]);
  Insert('<', x, 1); Insert('>', x, 99); Delete(x, 2, 1);
end;
begin
  s := 'ac'; Insert('b', s, 2); WriteLn(s);
  Insert(s + '-', s, Pos('c', s)); WriteLn(s);
  Insert('123456789012345678901234567890', s, 3); WriteLn(s, ' ', Length(s));
  s := 'hello world'; Delete(s, 6, 1); WriteLn(s); Delete(s, 6, 300); WriteLn(s);
  Delete(s, 9, 2); Delete(s, 1, 0); Delete(s, 1, -3); WriteLn(s); Delete(s, 1, 5);
  WriteLn('[', s, ']');
  Insert('xyz', s, 5); WriteLn(s); c := 'q'; Insert(c, s, 2); WriteLn(s);
  f := 'abcdefg'; Up(f); WriteLn(f);
  Str(42, s); WriteLn(s, '|'); Str(-1234567:10, s); WriteLn(s, '|'); i := -5; Str(i:4, s);
  WriteLn(s, '|');
  l := 2000000000; Str(l, f); WriteLn(f, '|'); Str(0:3, s); WriteLn(s, '|');
  Val('123', i, e); WriteLn(i, ' ', e); Val('-32768', i, e); WriteLn(i, ' ', e);
  i := 7; Val('12x', i, e); WriteLn(i, ' ', e); Val('', i, e); WriteLn(i, ' ', e);
  Val('40000', i, e); WriteLn(i, ' ', e); Val('$1aF', i, e); WriteLn(i, ' ', e);
  Val('$FFFF', i, e); WriteLn(i, ' ', e);
  Val('-2147483648', l, e); WriteLn(l, ' ', e); Val('2147483648', l, e); WriteLn(l, ' ', e);
  Val('99999999999', l, e); WriteLn(l, ' ', e); Val('+70000', l, e); WriteLn(l, ' ', e);
  s := '  17'; Val(Copy(s, 3, 2), r[2], r[1]); WriteLn(r[2], ' ', r[1]); Val(' 5', i, e);
  WriteLn(e); Val('-', i, e); WriteLn(e);
end.
