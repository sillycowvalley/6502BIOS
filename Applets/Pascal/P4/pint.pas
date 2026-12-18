{$S+}
(* Pascal-P4 interpreter, public domain (see LICENSE), from github.com/samiam95124/Pascal-P4;
   adapted for pas and the board: Applets/Pascal/Docs/P4.md *)
(*$c+,t-,d-,l+*)
(*Assembler and interpreter of Pascal code*)
(*K. Jensen, N. Wirth, Ch. Jacobi, ETH May 76*)

program pcode(input,output,prd,prr);

(* Note for the implementation.
   ===========================
This interpreter is written for the case where all the fundamental types
take one storage unit.
In an actual implementation, the handling of the sp pointer has to take
into account the fact that the types may have lengths different from one:
in push and pop operations the sp has to be increased and decreased not
by 1, but by a number depending on the type concerned.
However, where the number of units of storage has been computed by the
compiler, the value must not be corrected, since the lengths of the types
involved have already been taken into account.
                                                                 *)

(*********************************************************************

Adaption comments

Scott A. Moore samiam@moorecad.com

The purpose of my changes is to upgrade the code to ISO 7185.
Note that none of the changes are nonstandard, and in fact make the
code more, not less, standard.

- I detabbed it, at 8th tabs. Not everyone uses the same tab stops.
Use spaces please.

- In the "store" array, added "undef" case to record definition as
required by the standard.

- I removed unused variables in "assemble", "callsp", "load".

- I restored the number of spaces in various error strings to 25,
the length of beta. It looks like the program got tab expanded
incorrectly.

- Several opcodes that indicated different types were combined in the
original code. They worked because many of the basic variable types
were interchangable, such as integers and characters. This is not
true on other machines, and these needed to be broken out according
to type.

- Per the last item, 'ord' and 'chr' are no longer no-ops, so they
were added to both assemble and main (interpret).

The program originally came from this site:

http://www.cwi.nl/~steven/pascal.html

And they mention several changes made from the book form.

**********************************************************************)

label 1;
const codemax     =  600; (* increased this for testing [sam] *)
      pcmax       =  1200;
      maxstk      =   1500; (* size of variable store *)
      overi       =   1505; (* size of integer constant table = 5 *)
      (* increased for testing [sam] *)
      overr       =   1510; (* size of real constant table = 5 *)
      overs       =   1580; (* size of set constant table = 70 *)
      overb       =   1670;
      overm       = 2000; (* increased this for testing [sam] *)
      maxstr      = 2001; (* increased this for testing [sam] *)
      largeint    = 26144;
      begincode   = 3;
      inputadr    = 5;
      outputadr   = 6;
      prdadr      = 7;
      prradr      = 8;
      duminst     = 62;
      (* Parameterized length of strings in intermediate. It was already a
        comment, just changed to a real number. [sam] *)
      stringlgth      = 200(*16*);

type  bit4        = 0..15;
      bit6        = 0..127;
      bit20       = -26143..26143; (* increased for testing [sam] *)
      datatype    = (undef,int,reel,bool,sett,adr,mark,car);
      address     = -1..maxstr;
      beta        = packed array[1..25] of char; (*error message*)
      (* these types were added for CDC types [sam] *)
      settype     = set of 0..47; (* allow ascii [sam] *)
      alfa        = packed array[1..10] of char;

var   code        : array[0..codemax] of   (* the program *)
                      packed record  op1    :bit6;
                                     p1     :bit4;
                                     q1     :bit20;
                                     op2    :bit6;
                                     p2     :bit4;
                                     q2     :bit20
                             end;
      pc           : 0..pcmax;   (*program address register*)
      op : bit6; p : bit4; q : bit20;  (*instruction register*)

      store        : array [0..overm] of
                       record case datatype of
                                (* added null case [sam] *)
                                undef:  ();
                                int     :(vi :integer);
                                reel    :(vr :real);
                                bool    :(vb :boolean);
                                (* changed settype to global type [sam] *)
                                sett    :(vs :settype);
                                car     :(vc :char);
                                adr     :(va :address);
                                          (*address in store*)
                                mark    :(vm :integer)
                        end;
       mp,sp,np,ep : address;  (* address registers *)
       (*mp  points to beginning of a data segment
         sp  points to top of the stack
         ep  points to the maximum extent of the stack
         np  points to top of the dynamically allocated area*)

       interpreting: boolean;
       prd,prr     : text;(*prd for read only, prr for write only *)

       instr       : array[bit6] of alfa; (* mnemonic instruction codes *)
       cop         : array[bit6] of integer;
       sptable     : array[0..20] of alfa; (*standard functions and procedures*)

      (*locally used for interpreting one instruction*)
       ad,ad1      : address;
       b           : boolean;
       i,j,i1,i2   : integer;
       c           : char;
       i3          : integer; (* [sam] for needed its own index *)

(*--------------------------------------------------------------------*)

{$I pint1.inc}
{$I pint2.inc}
{$I pint3.inc}
{$I pint4.inc}
{$I pint5.inc}
{$I pint6.inc}
{$I pint7.inc}
