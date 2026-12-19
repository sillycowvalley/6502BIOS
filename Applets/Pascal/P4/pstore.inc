(* the store: an integer, a real or a set at a byte address *)
function geti(a: integer): integer;
begin iv.c[0] := store[a]; iv.c[1] := store[a+1]; geti := iv.i
end;

procedure puti(a, v: integer);
begin iv.i := v; store[a] := iv.c[0]; store[a+1] := iv.c[1]
end;

function getr(a: integer): real;
begin rv.c[0] := store[a]; rv.c[1] := store[a+1];
      rv.c[2] := store[a+2]; rv.c[3] := store[a+3]; getr := rv.r
end;

procedure putr(a: integer; v: real);
begin rv.r := v; store[a] := rv.c[0]; store[a+1] := rv.c[1];
      store[a+2] := rv.c[2]; store[a+3] := rv.c[3]
end;

procedure getset(a: integer);
var k: integer;
begin for k := 0 to 5 do sv.c[k] := store[a+k]
end;

procedure putset(a: integer);
var k: integer;
begin for k := 0 to 5 do store[a+k] := sv.c[k]
end;

procedure putb(a: integer; v: boolean);
begin if v then store[a] := chr(1) else store[a] := chr(0)
end;

(*------------------------------------------------------------------------*)

procedure pmd;
begin
   write(' pc =',pc-1:5,' op =',op:3,'  sp =',sp:5,'  mp =',mp:5,
        '  np =',np:5);
   writeln
end; (*pmd*)

procedure errori(msg: beta);
begin writeln; writeln(msg);
      pmd; goto 1
end;(*errori*)

function base(ld :integer): integer;
   var ad :integer;
begin  ad := mp;
   while ld>0 do
   begin  ad := geti(ad+6);  ld := ld-1
   end;
   base := ad
end; (*base*)

