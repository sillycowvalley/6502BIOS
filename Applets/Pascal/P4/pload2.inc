   procedure errorl(msg: beta); (*error in loading*)
   begin writeln;
      write(msg);
      goto 1 {halt}
   end; (*errorl*)

   procedure update(x: labelrg); (*when a label definition lx is found*)
      var curr,succ: integer;  (*resp. current element and successor element
                                 of a list of future references*)
          endlist: boolean;
   begin
      if labeltab[x].st=defined then errorl(' duplicated label        ')
      else begin
             if labeltab[x].val<>-1 then (*forward reference(s)*)
             begin curr:= labeltab[x].val; endlist:= false;
                while not endlist do
                      with code[curr] do
                      begin succ:= q;
                         q:= labelvalue;
                         if succ=-1 then endlist:= true
                                    else curr:= succ
                      end;
              end;
              labeltab[x].st := defined;
              labeltab[x].val:= labelvalue;
           end
   end;(*update*)

   procedure assemble; forward;

   procedure generate;(*generate segment of code*)
      var x: integer; (* label number *)
          again: boolean;
   begin
      again := true;
      while again do
            begin read(prd,ch);(* first character of line*)
                  case ch of
                       'i': readln(prd);
                       'l': begin read(prd,x);
                                  if not eoln(prd) then read(prd,ch);
                                  if ch='=' then read(prd,labelvalue)
                                            else labelvalue:= pc;
                                  update(x); readln(prd);
                            end;
                       'q': begin again := false; readln(prd) end;
                       ' ': begin read(prd,ch); assemble end
                  end;
            end
   end; (*generate*)

   procedure konst(n: integer); (* room for n bytes of constants at kp *)
   begin if kp + n > storemax + 1 then errorl(' constant table overflow ')
   end;

   procedure assemble; (*translate symbolic code into machine code and store*)
      var name :alfa;
          i,lb,ub :integer;

      procedure lookup(x: labelrg); (* search in label table*)
      begin case labeltab[x].st of
                entered: begin q := labeltab[x].val;
                           labeltab[x].val := pc
                         end;
                defined: q:= labeltab[x].val
            end(*case label..*)
      end;(*lookup*)

      procedure labelsearch;
         var x: labelrg;
      begin while (ch<>'l') and not eoln(prd) do read(prd,ch);
            read(prd,x); lookup(x)
      end;(*labelsearch*)

      procedure getname;
      begin  word[1] := ch;
         read(prd,word[2],word[3]);
         if not eoln(prd) then read(prd,ch) (*next character*);
         name := word
      end; (*getname*)

      procedure typesymbol;
        var i: integer;
      begin
        if ch <> 'i' then
          begin
            case ch of
              'a': i := 0;
              'r': i := 1;
              's': i := 2;
              'b': i := 3;
              'c': i := 4;
            end;
            op := cop[op]+i;
          end;
      end (*typesymbol*) ;
