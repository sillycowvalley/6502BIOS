program EraseIt;
{ ReadLn of strings and longints, Erase, Rename, and their errors under $I- }
var f : text; s : string[10]; l : longint; i : integer; c : char;
begin
  Assign(f, 'a.txt'); Rewrite(f); WriteLn(f, 'one line that is long'); WriteLn(f, 'two');
  WriteLn(f, '  -123456789 77 x'); WriteLn(f); Close(f);
  Reset(f); ReadLn(f, s); WriteLn('[', s, ']'); ReadLn(f, s); WriteLn('[', s, ']');
  ReadLn(f, l, i, c, c); WriteLn(l, ' ', i, c); ReadLn(f, s); WriteLn('[', s, ']', Eof(f));
  Close(f);
  s := 'b.txt'; Rename(f, s); Reset(f); Read(f, s); WriteLn(s); Close(f);
  Assign(f, 'a.txt'); {$I-} Reset(f); WriteLn(IOResult); Erase(f); WriteLn(IOResult);
  Rename(f, 'c'); WriteLn(IOResult); {$I+}
  Assign(f, 'b' + '.txt'); Erase(f); {$I-} Reset(f); {$I+} WriteLn(IOResult);
  Assign(f, 'q'); Rewrite(f); Close(f); Rename(f, 'r' + '1'); Reset(f); WriteLn(Eof(f)); Close(f);
  Erase(f); Halt
end.
