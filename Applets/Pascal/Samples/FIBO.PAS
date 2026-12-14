{ FIBO.PAS - /usr/src/pas/fibo.pas for Turbo Pascal 3.01A, as run for
  Turbo_Pascal_Z80_Reference.md. One line is added, the A- directive
  below: v3's default code, A+, keeps a routine's locals at fixed
  addresses and cannot recurse, so Fibo needs v3's recursive code.
  CR LF and a closing ^Z, as v3's editor writes a file. }
{$A-}
{ fibo.pas - Fibonacci by its recursion, Fibo(16) = 987: the benchmark
  of calls, beside the BYTE sieve and the integer Mandelbrot
  (Reggie16_Fibo.md). n itself for n of 1 or less, else the two calls
  below it added; 16 is the deepest Integer BASIC's sixteen GOSUBs
  reach, and every language runs it there.

      pas /usr/src/pas/fibo.pas /fibo
      time /fibo }
program Fibonacci;

function Fibo(n : integer) : integer;
begin
  if n <= 1 then
    Fibo := n
  else
    Fibo := Fibo(n - 1) + Fibo(n - 2)
end;

begin
  WriteLn('Fibo (', 16, ') = ', Fibo(16))
end.
