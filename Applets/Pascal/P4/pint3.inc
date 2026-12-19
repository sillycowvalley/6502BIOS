                                  read(prd,ch);
                                  if ch <> '''' then
                                    errorl(' illegal character       ');
                                end;
                           '(': begin  op := 8;  p := 4;
                                   s := [ ];  read(prd,ch);
                                   while ch<>')' do
                                   begin read(prd,s1,ch); s := s + [s1]
                                   end;
                                   store[scp].vs := s;  q := overr;
                                   repeat  q := q+1  until store[q].vs=s;
                                   if q=scp then
                                   begin  scp := scp+1;
                                      if scp=overs then
                                        errorl(' set table overflow      ');
                                   end
                                end
                           end (*case*)
                     end;

           26 (*chk*): begin typesymbol;
                         read(prd,lb,ub);
                         if op = 95 then q := lb
                         else
                         begin
                           store[bcp-1].vi := lb; store[bcp].vi := ub;
                           q := overs;
                           repeat  q := q+2
                           until (store[q-1].vi=lb)and (store[q].vi=ub);
                           if q=bcp then
                           begin  bcp := bcp+2;
                              if bcp=overb then
                                errorl(' boundary table overflow ');
                           end
                         end
                       end;

           56 (*lca*): begin
                         if mcp + stringlgth >= overm then
                           errorl(' multiple table overflow ');
                         mcp := mcp+stringlgth;
                         q := mcp;
                         (* changed to use global constant [sam] *)
                         for i := 0 to stringlgth-1 (*stringlgth*) do
                         begin read(prd,ch);
                           store[q+i].vc := ch
                         end;
                       end;

          6 (*sto*): typesymbol;

          (* added ord and chr back as operators [sam] *)

          27,28,29,30,31,32,33,34,35,36,37,38,39,40,41,42,43,44,45,46,47,
          48,49,50,51,52,53,54,58, 60:  ; (*added chr*)

          59 (*ord*): begin case ch of
                              'i': p := 1;
                              'r': p := 2;
                              'b': p := 3;
                              's': p := 4;
                              'c': p := 6;
                          end
                    end;

          (* removed [sam] *)
          (*ord,chr*)
          (*59,60: goto 1;*)

          61 (*ujc*): ; (*must have same length as ujp*)

      end; (*case*)

      (* store instruction *)
      with code[pc div 2] do
         if odd(pc) then
         begin  op2 := op; p2 := p; q2 := q
         end  else
         begin  op1 := op; p1 := p; q1 := q
         end;
      pc := pc+1;
      (*1:*) readln(prd); (* removed this label [sam] *)
   end; (*assemble*)

begin (*load*)
   init;
   generate;
   pc := 0;
   generate;
end; (*load*)

(*------------------------------------------------------------------------*)

procedure pmd;
   var s :integer; i: integer;

   procedure pt;
   begin  write(s:6);
      if abs(store[s].vi) < maxint then write(store[s].vi)
      else write('too big ');
      s := s - 1;
      i := i + 1;
      if i = 4 then
         begin writeln(output); i := 0 end;
   end; (*pt*)

begin
   write(' pc =',pc-1:5,' op =',op:3,'  sp =',sp:5,'  mp =',mp:5,
        '  np =',np:5);
   writeln; writeln('--------------------------------------');

   s := sp; i := 0;
   while s>=0 do pt;
   s := maxstk;
   while s>=np do pt;
end; (*pmd*)

procedure errori(msg: beta);
begin writeln; writeln(msg);
      pmd; goto 1
end;(*errori*)

function base(ld :integer):address;
   var ad :address;
begin  ad := mp;
   while ld>0 do
   begin  ad := store[ad+1].vm;  ld := ld-1
   end;
   base := ad
end; (*base*)

procedure compare;
(*comparing is only correct if result by comparing integers will be*)
begin
  i1 := store[sp].va;
  i2 := store[sp+1].va;
  i := 0; b := true;
  while b and (i<>q) do
    if store[i1+i].vi = store[i2+i].vi then i := i+1
    else b := false
end; (*compare*)

(* unused variables removed [sam] *)
procedure callsp;
   var line: boolean; (*adptr(*,adelnt: address;*)
       (*i: integer;*)

   procedure readi(var f:text);
      var ad: address;
   begin ad:= store[sp-1].va;
         read(f,store[ad].vi);
         store[store[sp].va].vc := f^;
         sp:= sp-2
   end;(*readi*)

   procedure readr(var f: text);
      var ad: address;
   begin ad:= store[sp-1].va;
         read(f,store[ad].vr);
         store[store[sp].va].vc := f^;
         sp:= sp-2
   end;(*readr*)

   procedure readc(var f: text);
      var c: char; ad: address;
   begin read(f,c);
         ad:= store[sp-1].va;
         store[ad].vc := c;
         store[store[sp].va].vc := f^;
         store[store[sp].va].vi := ord(f^);
         sp:= sp-2
   end;(*readc*)

   procedure writestr(var f: text);
      var i,j,k: integer;
          ad: address;
   begin ad:= store[sp-3].va;
         k := store[sp-2].vi; j := store[sp-1].vi;
         (* j and k are numbers of characters *)
         if k>j then for i:=1 to k-j do write(f,' ')
