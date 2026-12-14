{ MANDEL.PAS - /usr/src/pas/mandelbrot.pas for Turbo Pascal 3.01A, as
  run for Turbo_Pascal_Z80_Reference.md: Ken's listing as it stands;
  v3 has the typed constant it draws with. The name is cut to v3's
  eight characters. CR LF and a closing ^Z, as v3's editor writes a
  file. }
{ mandelbrot.pas - the Mandelbrot set in characters, 79 columns by
  25 rows, in whole numbers: the integer Mandelbrot of Gordon's
  TinyBasic.

      pas /usr/src/pas/mandelbrot.pas /mandelbrot
      time /mandelbrot

  A number is held in fiftieths, 50 being 1. Column x and row y are
  the point c = x*229/100 + y*416/100 i, and z = z*z + c from z = c
  until z is outside the circle of radius about 2, or 16 times; the
  character is the count, and a point that stays inside is a blank.
  z*z's 2ab is 2(a*q + a*s/50), with b = 50q + s, so that no product
  passes 32767. }
program Mandelbrot;

const
  Glyphs : string[16] = '.,''~=+:;*%&$OXB#';

var
  x, y, c, d, n : integer;
  a, b, p, q, s, t : integer;
  outside : boolean;

begin
  for y := -12 to 12 do
  begin
    for x := -49 to 29 do
    begin
      c := x * 229 div 100;
      d := y * 416 div 100;
      a := c;
      b := d;
      n := 0;
      outside := false;
      while (n < 16) and not outside do
      begin
        q := b div 50;
        s := b - q * 50;
        t := (a * a - b * b) div 50 + c;
        b := 2 * (a * q + a * s div 50) + d;
        a := t;
        p := a div 50;
        q := b div 50;
        if p * p + q * q >= 5 then
          outside := true
        else
          n := n + 1
      end;
      if outside then
        Write(Glyphs[n + 1])
      else
        Write(' ')
    end;
    WriteLn
  end
end.
