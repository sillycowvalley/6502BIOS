program overlays;
{ Overlays (PasOverlayTests): one, two and fact take turns in one area, three and never in another }
var total, i : integer;

procedure helper(n : integer); forward;

overlay procedure one(n : integer);
  procedure inner;
  begin writeln('  one.inner ', n) end;
begin
  writeln('one ', n);
  inner;
  if n > 0 then helper(n - 1);
  writeln('one back ', n);
  total := total + 1
end;

overlay procedure two(n : integer);
begin
  writeln('two ', n);
  if n > 0 then one(n - 1);
  writeln('two back ', n);
  total := total + 10
end;

overlay function fact(n : integer) : integer;
begin
  if n <= 1 then fact := 1 else fact := n * fact(n - 1)
end;

procedure helper;
begin
  writeln('helper ', n);
  two(n);
  writeln('helper back ', n)
end;

overlay function three(n : integer) : integer;
begin
  one(0);
  three := fact(n) + 1
end;

overlay procedure never;
begin writeln('never called') end;

begin
  total := 0; one(3);
  writeln(fact(7));
  writeln(three(5));
  for i := 1 to 3 do begin one(0); two(0) end;
  writeln('total ', total)
end.
