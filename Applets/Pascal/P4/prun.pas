{$S+}
(* Pascal-P4's interpreter for a P-code program in a code file
   (Applets/Pascal/Docs/P4.md), as pasm and join make it: prun name [input
   [output]] runs name.bin. Its instructions are paged from the card as they
   are run, so a program can be far bigger than memory; the rest is pint's (the
   store, the instructions) *)

program prun(input,output,prd,prr);

label 1;
const storemax    = 10239;  (* the store: bytes 0..storemax; the code file is
                               made for it *)
      npages      =   14;   (* the pages of instructions kept: 128
                               instructions, 512 bytes each *)
      maxpage     =  127;   (* the code's last page: 16,384 instructions *)
      inputadr    =   14;
      outputadr   =   15;
      prdadr      =   16;
      prradr      =   17;

type  beta        = packed array[1..25] of char; (*error message*)
      settype     = set of 0..47;
      int2        = integer;   (* 2 bytes *)
      real4       = real;      (* 4 bytes *)

var   code        : array[0..1791] of   (* the pages kept: npages * 128 *)
                      record op, p: char; q: integer end;
      map         : array[0..maxpage] of integer;  (* a page's place in code,
                                                      or -1 *)
      owner       : array[0..13] of integer;       (* the page in each place,
                                                      or -1 *)
      stamp       : array[0..13] of integer;       (* when each place was last
                                                      turned to *)
      clock       : integer;
      page, base0 : integer;   (* the page being run and its place's first
                                  instruction *)
      misses      : integer;
      pc          : integer;   (*program address register*)
      op, p, q    : integer;   (*instruction register*)

      store       : array [0..storemax] of char;
      iv          : record case integer of 0: (i: int2);
                      1: (c: array[0..1] of char) end;
      rv          : record case integer of 0: (r: real4);
                      1: (c: array[0..3] of char) end;
      sv          : record case integer of 0: (s: settype);
                      1: (c: array[0..5] of char) end;
      mp,sp,np,ep : integer;  (* address registers *)
      kbase       : integer;  (* the constants: from kbase *)
      nilval      : integer;

      interpreting: boolean;
      prd,prr     : text;
      fin         : text;     (* the program's input when a file is named *)
      usefile     : boolean;
      prrshut     : boolean;   (* prr is not open *)
      fname, cname, bname: string;   (* bname: the code file *)
      cblock      : integer;   (* the code's first block (256 bytes) in it *)

      (*locally used for interpreting one instruction*)
      ad,ad1      : integer;
      b           : boolean;
      i,j,n,i1,i2 : integer;
      r1,r2       : real;
      s1,s2       : settype;

(*--------------------------------------------------------------------*)

{$I pstore.inc}
{$I pexec1.inc}
{$I pexec2.inc}

(* to page pg of the code: read from the card into the place least lately
   turned to if it is not kept *)
procedure turn(pg: integer);
var s, k: integer;
begin
  if (pg < 0) or (pg > maxpage) then errori(' jump out of the code    ');
  s := map[pg];
  if s < 0 then
  begin s := 0;
    for k := 1 to npages-1 do if stamp[k] < stamp[s] then s := k;
    if owner[s] >= 0 then map[owner[s]] := -1;
    k := ReadAt(bname, cblock + pg * 2, code[s*128], 512);
    map[pg] := s; owner[s] := pg; misses := misses+1
  end;
  clock := clock+1;
  if clock = 32000 then
  begin for k := 0 to npages-1 do stamp[k] := 0; clock := 1
  end;
  stamp[s] := clock;
  page := pg; base0 := s*128
end;

procedure start; (* the code file's header: its constants into the store *)
var k: integer;
begin
  cname := ParamStr(1);
  bname := cname + '.bin';
  k := ReadAt(bname, 0, store[0], 12);
  if (k <> 12) or (store[0] <> 'P') or (store[1] <> '4') then
  begin writeln('not a P-code file'); goto 1 end;
  if geti(8) <> storemax+1 then
  begin writeln('made for another store'); goto 1 end;
  kbase := geti(4);
  cblock := geti(10);
  k := ReadAt(bname, 1, store[kbase], geti(6));
  for k := 0 to maxpage do map[k] := -1;
  for k := 0 to npages-1 do begin owner[k] := -1; stamp[k] := 0 end;
  clock := 0; misses := 0; page := -1
end;

begin (* main *)
  prrshut := true;
  if ParamCount < 1 then
    begin writeln('usage: prun name [input [output]]'); goto 1 end;
  start;
  usefile := ParamCount >= 2;
  if usefile then
    begin fname := ParamStr(2); assign(fin, fname); reset(fin) end;
  fname := 'prr';
  if ParamCount >= 3 then fname := ParamStr(3);
  assign(prr, fname);
  rewrite(prr); prrshut := false;
  nilval := storemax+1;
  writeln(output);
  pc := 0; sp := 0; mp := 0; np := kbase; ep := 14;
  if usefile then store[inputadr] := fin^
  else store[inputadr] := ' ';
  store[prdadr] := ' ';
  interpreting := true;

  while interpreting do
  begin
    (*fetch*)
    if (pc shr 7) <> page then turn(pc shr 7);
    i := base0 + (pc and 127);
    op := ord(code[i].op); p := ord(code[i].p); q := code[i].q;
    pc := pc+1;

{$I pexec3.inc}
{$I pexec4.inc}
  end; (*while interpreting*)

1 : if not prrshut then close(prr)
end.
