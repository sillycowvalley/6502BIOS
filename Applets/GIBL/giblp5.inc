{ giblp5.inc: part of giblp.pas (giblp.pas has the notes) }

{ the handlers by number, as the IL names them }
procedure ml;
begin
    if n <= 37 then
    begin
      if n <= 18 then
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
          if n <= 13 then
          begin
            if n <= 11 then
              if n = 10 then resetCursor else listProg
            else
              if n = 12 then stmtDone else stmtNext
          end
          else
          begin
            if n <= 15 then
              if n = 14 then oldProg else doDir
            else
            begin
              if n <= 16 then
                getName
              else
                if n = 17 then doLd else doSv
            end
          end
        end
      end
      else
      begin
        if n <= 27 then
        begin
          if n <= 22 then
          begin
            if n <= 20 then
              if n = 19 then progStart else testVar
            else
              if n = 21 then storeV else pokeByte
          end
          else
          begin
            if n <= 24 then
              if n = 23 then pokeWord else doIF
            else
            begin
              if n <= 25 then
                runMode
              else
                if n = 26 then untilOp else saveDo
            end
          end
        end
        else
        begin
          if n <= 32 then
          begin
            if n <= 29 then
              if n = 28 then saveSub else doGoto
            else
            begin
              if n <= 30 then
                returnSub
              else
                if n = 31 then nextV else nextV1
            end
          end
          else
          begin
            if n <= 34 then
              if n = 33 then push1 else saveFor
            else
            begin
              if n <= 35 then
                seedRnd
              else
                if n = 36 then putString else moveString
            end
          end
        end
      end
    end
    else
    begin
      if n <= 55 then
      begin
        if n <= 46 then
        begin
          if n <= 41 then
          begin
            if n <= 39 then
              if n = 38 then pStringP else pStringV
            else
              if n = 40 then pHex else pDec
          end
          else
          begin
            if n <= 43 then
              if n = 42 then vdu else restoreCursor
            else
            begin
              if n <= 44 then
                iString
              else
                if n = 45 then progFin else callML
            end
          end
        end
        else
        begin
          if n <= 50 then
          begin
            if n <= 48 then
              if n = 47 then comment else doCh
            else
              if n = 49 then syntaxErr else EQ
          end
          else
          begin
            if n <= 52 then
              if n = 51 then LEQ else NEQ
            else
            begin
              if n <= 53 then
                LSS
              else
                if n = 54 then GEQ else GTR
            end
          end
        end
      end
      else
      begin
        if n <= 64 then
        begin
          if n <= 59 then
          begin
            if n <= 57 then
              if n = 56 then NEG else ADD
            else
              if n = 58 then SUB else orOP
          end
          else
          begin
            if n <= 61 then
              if n = 60 then eorOP else ilReturn
            else
            begin
              if n <= 62 then
                MUL
              else
                if n = 63 then divOp else modOp
            end
          end
        end
        else
        begin
          if n <= 69 then
          begin
            if n <= 66 then
              if n = 65 then andOP else loadV
            else
            begin
              if n <= 67 then
                getHex
              else
                if n = 68 then peekByte else peekWord
            end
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
      end
    end
end;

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
