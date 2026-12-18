{ giblp5.inc: part of giblp.pas (giblp.pas has the notes) }

procedure ml2(n : integer);
begin
  if n <= 47 then
  begin
    if n <= 42 then
    begin
      if n <= 40 then
        if n = 39 then pStringV else pHex
      else
        if n = 41 then pDec else vdu
    end
    else
    begin
      if n <= 44 then
        if n = 43 then restoreCursor else iString
      else
      begin
        if n <= 45 then
          progFin
        else
          if n = 46 then callML else comment
      end
    end
  end
  else
  begin
    if n <= 52 then
    begin
      if n <= 49 then
        if n = 48 then doCh else syntaxErr
      else
      begin
        if n <= 50 then
          EQ
        else
          if n = 51 then LEQ else NEQ
      end
    end
    else
    begin
      if n <= 54 then
        if n = 53 then LSS else GEQ
      else
      begin
        if n <= 55 then
          GTR
        else
          if n = 56 then NEG else ADD
      end
    end
  end
end;

procedure ml3(n : integer);
begin
  if n <= 65 then
  begin
    if n <= 61 then
    begin
      if n <= 59 then
        if n = 58 then SUB else orOP
      else
        if n = 60 then eorOP else ilReturn
    end
    else
    begin
      if n <= 63 then
        if n = 62 then MUL else divOp
      else
        if n = 64 then modOp else andOP
    end
  end
  else
  begin
    if n <= 69 then
    begin
      if n <= 67 then
        if n = 66 then loadV else getHex
      else
        if n = 68 then peekByte else peekWord
    end
    else
    begin
      if n <= 71 then
        if n = 70 then notOP else doGetChar
      else
      begin
        if n <= 72 then
          getTop
        else
          if n = 73 then getPage else getRnd
      end
    end
  end
end;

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
