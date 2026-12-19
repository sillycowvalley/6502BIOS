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

procedure load;
   const maxlabel = 400;
   type  labelst  = (entered,defined); (*label situation*)
         labelrg  = 0..maxlabel;       (*label range*)
         labelrec = record
                          val: integer;
                           st: labelst
                    end;
   var  word : array[1..10] of char; ch  : char;
        labeltab: array[labelrg] of labelrec;
        labelvalue: integer;
        setat: array[1..maxsets] of integer; nsets: integer;

   procedure init;
      var i: integer;
   begin instr[ 0]:='lod       ';       instr[ 1]:='ldo       ';
         instr[ 2]:='str       ';       instr[ 3]:='sro       ';
         instr[ 4]:='lda       ';       instr[ 5]:='lao       ';
         instr[ 6]:='sto       ';       instr[ 7]:='ldc       ';
         instr[ 8]:='...       ';       instr[ 9]:='ind       ';
         instr[10]:='inc       ';       instr[11]:='mst       ';
         instr[12]:='cup       ';       instr[13]:='ent       ';
         instr[14]:='ret       ';       instr[15]:='csp       ';
         instr[16]:='ixa       ';       instr[17]:='equ       ';
         instr[18]:='neq       ';       instr[19]:='geq       ';
         instr[20]:='grt       ';       instr[21]:='leq       ';
         instr[22]:='les       ';       instr[23]:='ujp       ';
         instr[24]:='fjp       ';       instr[25]:='xjp       ';
         instr[26]:='chk       ';       instr[27]:='eof       ';
         instr[28]:='adi       ';       instr[29]:='adr       ';
         instr[30]:='sbi       ';       instr[31]:='sbr       ';
         instr[32]:='sgs       ';       instr[33]:='flt       ';
         instr[34]:='flo       ';       instr[35]:='trc       ';
         instr[36]:='ngi       ';       instr[37]:='ngr       ';
         instr[38]:='sqi       ';       instr[39]:='sqr       ';
         instr[40]:='abi       ';       instr[41]:='abr       ';
         instr[42]:='not       ';       instr[43]:='and       ';
         instr[44]:='ior       ';       instr[45]:='dif       ';
         instr[46]:='int       ';       instr[47]:='uni       ';
         instr[48]:='inn       ';       instr[49]:='mod       ';
         instr[50]:='odd       ';       instr[51]:='mpi       ';
         instr[52]:='mpr       ';       instr[53]:='dvi       ';
         instr[54]:='dvr       ';       instr[55]:='mov       ';
         instr[56]:='lca       ';       instr[57]:='dec       ';
         instr[58]:='stp       ';       instr[59]:='ord       ';
         instr[60]:='chr       ';       instr[61]:='ujc       ';

         sptable[ 0]:='get       ';     sptable[ 1]:='put       ';
         sptable[ 2]:='rst       ';     sptable[ 3]:='rln       ';
         sptable[ 4]:='new       ';     sptable[ 5]:='wln       ';
         sptable[ 6]:='wrs       ';     sptable[ 7]:='eln       ';
         sptable[ 8]:='wri       ';     sptable[ 9]:='wrr       ';
         sptable[10]:='wrc       ';     sptable[11]:='rdi       ';
         sptable[12]:='rdr       ';     sptable[13]:='rdc       ';
         sptable[14]:='sin       ';     sptable[15]:='cos       ';
         sptable[16]:='exp       ';     sptable[17]:='log       ';
         sptable[18]:='sqt       ';     sptable[19]:='atn       ';
         sptable[20]:='sav       ';

         cop[ 0] := 105;  cop[ 1] :=  65;
         cop[ 2] :=  70;  cop[ 3] :=  75;
         cop[ 6] :=  80;  cop[ 9] :=  85;
         cop[10] :=  90;  cop[26] :=  95;
         cop[57] := 100;

         pc  := begincode;
         kbase := storemax + 1 - ksize; kp := kbase; nsets := 0;
         nilval := storemax + 1;
         for i:= 1 to 10 do word[i]:= ' ';
         for i:= 0 to maxlabel do
             with labeltab[i] do begin val:=-1; st:= entered end;
         assign(prd, 'prd'); (* the board: the P-code in the file prd *)
         reset(prd);
   end;(*init*)
