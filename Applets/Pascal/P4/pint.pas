{$S+}
(* Pascal-P4 interpreter, public domain (see LICENSE), from github.com/samiam95124/Pascal-P4;
   adapted for pas and the board: Applets/Pascal/Docs/P4.md. pint loads the P-code in the
   file prd and runs it. The store is bytes: an integer
   or an address 2, a real 4, a set 6, a char or a boolean 1, on the stack too; the mark
   stack 14 (the result 0, sl 6, dl 8, ep 10, ra 12) *)
(*Assembler and interpreter of Pascal code*)
(*K. Jensen, N. Wirth, Ch. Jacobi, ETH May 76*)

program pcode(input,output,prd,prr);

label 1;
const pcmax       =  400;   (* the board: 400 instructions *)
      storemax    = 4095;   (* the store: bytes 0..storemax *)
      ksize       = 1024;   (* its last ksize bytes: the constants *)
      maxsets     =   80;   (* distinct set constants *)
      begincode   =    3;
      inputadr    =   14;
      outputadr   =   15;
      prdadr      =   16;
      prradr      =   17;
      duminst     =   62;

type  beta        = packed array[1..25] of char; (*error message*)
      settype     = set of 0..47;
      alfa        = packed array[1..10] of char;
      int2        = integer;   (* 2 bytes *)
      real4       = real;      (* 4 bytes *)

var   code        : array[0..pcmax] of   (* the program *)
                      record op, p: char; q: integer end;
      pc          : integer;   (*program address register*)
      op, p, q    : integer;   (*instruction register*)

      store       : array [0..storemax] of char;
      iv          : record case integer of 0: (i: int2); 1: (c: array[0..1] of char) end;
      rv          : record case integer of 0: (r: real4); 1: (c: array[0..3] of char) end;
      sv          : record case integer of 0: (s: settype); 1: (c: array[0..5] of char) end;
      mp,sp,np,ep : integer;  (* address registers *)
      (*mp  points to beginning of a data segment
        sp  points to the first free byte of the stack
        ep  points to the maximum extent of the stack
        np  points to top of the dynamically allocated area*)
      kbase, kp   : integer;  (* the constants: from kbase, the next at kp *)
      nilval      : integer;

      interpreting: boolean;
      prd,prr     : text;(*prd for read only, prr for write only *)
      fin         : text;     (* the program's input when a file is named *)
      usefile     : boolean;  (* false: pint's programs read the console *)

      instr       : array[0..127] of alfa; (* mnemonic instruction codes *)
      cop         : array[0..127] of integer;
      sptable     : array[0..20] of alfa; (*standard functions and procedures*)

      (*locally used for interpreting one instruction*)
      ad,ad1      : integer;
      b           : boolean;
      i,j,n,i1,i2 : integer;
      r1,r2       : real;
      s1,s2       : settype;

(*--------------------------------------------------------------------*)

{$I pstore.inc}
{$I pload1.inc}
{$I pload2.inc}
{$I pload3.inc}
{$I pexec1.inc}
{$I pexec2.inc}

begin (* main *)
  assign(prd, 'prd'); (* the board: the P-code in the file prd, output to prr *)
  usefile := false;
  assign(prr, 'prr');
  rewrite(prr);
  load; (* assembles and stores code *)
  writeln(output); (* for testing *)
  pc := 0; sp := 0; mp := 0; np := kbase; ep := 14;
  if usefile then store[inputadr] := fin^
  else store[inputadr] := ' '; (* the board: input^ would wait for a line typed *)
  store[prdadr] := ' ';
  interpreting := true;

  while interpreting do
  begin
    (*fetch*)
    op := ord(code[pc].op); p := ord(code[pc].p); q := code[pc].q;
    pc := pc+1;

{$I pexec3.inc}
{$I pexec4.inc}
  end; (*while interpreting*)

1 : close(prr)
end.
