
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

procedure callsp;
   var line: boolean; f: integer;

   procedure readi(var f:text);
      var v: integer;
   begin read(f,v); puti(geti(sp-4), v);
         store[geti(sp-2)] := f^;
         sp:= sp-4
   end;(*readi*)

   procedure readr(var f: text);
      var v: real;
   begin read(f,v); putr(geti(sp-4), v);
         store[geti(sp-2)] := f^;
         sp:= sp-4
   end;(*readr*)

   procedure readc(var f: text);
      var c: char;
   begin read(f,c);
         store[geti(sp-4)] := c;
         store[geti(sp-2)] := f^;
         sp:= sp-4
   end;(*readc*)

   procedure writestr(var f: text);
      var i,j,k: integer;
          ad: integer;
   begin ad:= geti(sp-8);
         k := geti(sp-6); j := geti(sp-4);
         (* j and k are numbers of characters *)
         if k>j then for i:=1 to k-j do write(f,' ')
                else j:= k;
         for i := 0 to j-1 do write(f,store[ad+i]);
         sp:= sp-8
   end;(*writestr*)

   procedure getfile(var f: text);
   begin get(f); store[geti(sp-2)] := f^;
         sp:=sp-2
   end;(*getfile*)

   procedure putfile(var f: text);
   begin f^:= store[geti(sp-2)]; put(f);
         sp:= sp-2;
   end;(*putfile*)

begin (*callsp*)
      f := geti(sp-2); (* the file's address, on top *)
      case q of
           0 (*get*): case f of
                           inputadr: getfile(input);
                           outputadr: errori(' get on output file      ');
                           prdadr: getfile(prd);
                           prradr: errori(' get on prr file         ')
                      end;
           1 (*put*): case f of
                           inputadr: errori(' put on read file        ');
                           outputadr: putfile(output);
                           prdadr: errori(' put on prd file         ');
                           prradr: putfile(prr)
                      end;
           2 (*rst*): begin
                        (*for testphase*)
                        np := f; sp := sp-2
                      end;
           3 (*rln*): begin case f of
                                 inputadr: begin readln(input);
                                      store[inputadr] := input^
                                    end;
                                 outputadr: errori(' readln on output file   ');
                                 prdadr: begin readln(prd);
                                      store[prdadr] := prd^
                                    end;
                                 prradr: errori(' readln on prr file      ')
                            end;
                            sp:= sp-2
                      end;
           4 (*new*): begin ad:= np-f;
                      (*top of stack gives the length in bytes *)
                            if ad <= ep then
                              errori(' store overflow          ');
                            np:= ad; puti(geti(sp-4), np);
                            sp:=sp-4
                      end;
           5 (*wln*): begin case f of
                                 inputadr: errori(' writeln on input file   ');
                                 outputadr: writeln(output);
                                 prdadr: errori(' writeln on prd file     ');
                                 prradr: writeln(prr)
                            end;
                            sp:= sp-2
                      end;
           6 (*wrs*): case f of
                           inputadr: errori(' write on input file     ');
                           outputadr: writestr(output);
                           prdadr: errori(' write on prd file       ');
                           prradr: writestr(prr)
                      end;
           7 (*eln*): begin case f of
                                 inputadr: line:= eoln(input);
                                 outputadr: errori(' eoln output file        ');
                                 prdadr: line:=eoln(prd);
                                 prradr: errori(' eoln on prr file        ')
                            end;
                            sp := sp-2; putb(sp, line); sp := sp+1
                      end;
           8 (*wri*): begin case f of
                                 inputadr: errori(' write on input file     ');
                                 outputadr: write(output, geti(sp-6): geti(sp-4));
                                 prdadr: errori(' write on prd file       ');
                                 prradr: write(prr, geti(sp-6): geti(sp-4))
                            end;
                            sp:=sp-6
                      end;
           9 (*wrr*): begin case f of
                                 inputadr: errori(' write on input file     ');
                                 outputadr: write(output, getr(sp-8): geti(sp-4));
                                 prdadr: errori(' write on prd file       ');
                                 prradr: errori(' write real on prr file  ')
                            end;
                            sp:=sp-8
                      end;
           10(*wrc*): begin case f of
                                 inputadr: errori(' write on input file     ');
                                 outputadr: write(output, store[sp-5]: geti(sp-4));
                                 prdadr: errori(' write on prd file       ');
                                 prradr: write(prr, store[sp-5]: geti(sp-4))
                            end;
                            sp:=sp-5
                      end;
