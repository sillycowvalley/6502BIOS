                          (store[sp].vc > store[q].vc) then
                        errori(' value out of range      ');

          27 (*eof*): begin  i := store[sp].vi;
                       if i=inputadr then
                       begin store[sp].vb := eof(input);
                       end else errori(' code in error           ')
                      end;

          28 (*adi*): begin  sp := sp-1;
                       store[sp].vi := store[sp].vi + store[sp+1].vi
                      end;

          29 (*adr*): begin  sp := sp-1;
                       store[sp].vr := store[sp].vr + store[sp+1].vr
                      end;

          30 (*sbi*): begin sp := sp-1;
                       store[sp].vi := store[sp].vi - store[sp+1].vi
                      end;

          31 (*sbr*): begin  sp := sp-1;
                       store[sp].vr := store[sp].vr - store[sp+1].vr
                      end;

          32 (*sgs*): store[sp].vs := [store[sp].vi];

          33 (*flt*): store[sp].vr := store[sp].vi;

          34 (*flo*): store[sp-1].vr := store[sp-1].vi;

          35 (*trc*): store[sp].vi := trunc(store[sp].vr);

          36 (*ngi*): store[sp].vi := -store[sp].vi;

          37 (*ngr*): store[sp].vr := -store[sp].vr;

          38 (*sqi*): store[sp].vi := sqr(store[sp].vi);

          39 (*sqr*): store[sp].vr := sqr(store[sp].vr);

          40 (*abi*): store[sp].vi := abs(store[sp].vi);

          41 (*abr*): store[sp].vr := abs(store[sp].vr);

          42 (*not*): store[sp].vb := not store[sp].vb;

          43 (*and*): begin  sp := sp-1;
                       store[sp].vb := store[sp].vb and store[sp+1].vb
                      end;

          44 (*ior*): begin  sp := sp-1;
                       store[sp].vb := store[sp].vb or store[sp+1].vb
                      end;

          45 (*dif*): begin  sp := sp-1;
                       store[sp].vs := store[sp].vs - store[sp+1].vs
                      end;

          46 (*int*): begin  sp := sp-1;
                       store[sp].vs := store[sp].vs * store[sp+1].vs
                      end;

          47 (*uni*): begin  sp := sp-1;
                       store[sp].vs := store[sp].vs + store[sp+1].vs
                      end;

          48 (*inn*): begin
                       sp := sp - 1; i := store[sp].vi;
                       store[sp].vb := i in store[sp+1].vs;
                      end;

          49 (*mod*): begin  sp := sp-1;
                       store[sp].vi := store[sp].vi mod store[sp+1].vi
                      end;

          50 (*odd*): store[sp].vb := odd(store[sp].vi);

          51 (*mpi*): begin  sp := sp-1;
                       store[sp].vi := store[sp].vi * store[sp+1].vi
                      end;

          52 (*mpr*): begin  sp := sp-1;
                       store[sp].vr := store[sp].vr * store[sp+1].vr
                      end;

          53 (*dvi*): begin  sp := sp-1;
                       store[sp].vi := store[sp].vi div store[sp+1].vi
                      end;

          54 (*dvr*): begin  sp := sp-1;
                       store[sp].vr := store[sp].vr / store[sp+1].vr
                      end;

          55 (*mov*): begin i1 := store[sp-1].va;
                       i2 := store[sp].va; sp := sp-2;
                       for i3 := 0 to q-1 do store[i1+i3] := store[i2+i3]
                       (* q is a number of storage units *)
                      end;

          56 (*lca*): begin  sp := sp+1;
                       store[sp].va := q;
                      end;

          (* these were broken out by type [sam] *)
          100,101,102,
          57 (*dec*): store[sp].vi := store[sp].vi-q;
          103 (*decb*): store[sp].vb := pred(store[sp].vb);
          104 (*decc*): store[sp].vc := chr(ord(store[sp].vc)-q);

          58 (*stp*): interpreting := false;

          59 (*ord*): (*only used to change the tagfield*)
                      (*expanded back to take care of char and boolean cases
                        [sam]*)
                      begin
                         if p = 3 then store[sp].vi := ord(store[sp].vb)
                         else if p = 6 then store[sp].vi := ord(store[sp].vc)
                      end;

          60 (*chr*): store[sp].vc := chr(store[sp].vi); (*added chr back [sam]*)

          61 (*ujc*): errori(' case - error            ');
    end
  end; (*while interpreting*)

1 :
end.

