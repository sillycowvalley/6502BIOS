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
