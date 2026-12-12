// The integer Mandelbrot of Gordon's TinyBasic: 79 x 25 characters, numbers in fiftieths
// (fixed point, 50 = 1). The same work as Benchmarks/Mandelbrot.asm: prints the picture
// and the time in ms.
void main() {
    char* glyphs;
    int x;
    int y;
    int a;
    int b;
    int c;
    int d;
    int p;
    int q;
    int s;
    int t;
    int n;
    long start;

    glyphs = ".,'~=+:;*%&$OXB#";
    start = millis();
    for (y = -12; y <= 12; y++) {
        for (x = -49; x <= 29; x++) {
            c = x * 229 / 100;
            d = y * 416 / 100;
            a = c;
            b = d;
            n = 0;
            while (n < 16) {
                q = b / 50;
                s = b - q * 50;
                t = (a * a - b * b) / 50 + c;
                b = 2 * (a * q + a * s / 50) + d;
                a = t;
                p = a / 50;
                q = b / 50;
                if (p * p + q * q >= 5) {
                    break;
                }
                n++;
            }
            if (n < 16) {
                putchar(glyphs[n]);
            } else {
                putchar(' ');
            }
        }
        putchar('\n');
    }
    printf("%ld ms\n", millis() - start);
}
