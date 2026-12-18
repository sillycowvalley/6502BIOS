// cc's bitwise test (CcTests.BitsAndShifts): ^ ~ << >> on char, int and long, by constants and
// by variables, <<= and >>=, and their precedence. Each line prints what it checks.
int gi;
long gl;
char gc;

int shl(int v, int n) {
    return v << n;
}

int shr(int v, int n) {
    return v >> n;
}

long lshl(long v, char n) {
    return v << n;
}

long lshr(long v, int n) {
    return v >> n;
}

void main() {
    int i;
    int j;
    int n;
    long l;
    long m;
    char c;
    char d;
    char* p;

    i = 0x1234;
    j = 0x0FF0;
    printf("xor %x %x %x\n", i ^ j, i ^ 0x00FF, 0x55 ^ 0xAA);
    c = 0x5A;
    d = 0x0F;
    printf("cxor %x %d\n", c ^ d, c ^ 300);
    l = 0x12345678;
    m = 0x0F0F0F0F;
    printf("lxor %lx %lx\n", l ^ m, l ^ 1);
    i = i ^ j;
    gi = 0x00F0;
    gi = gi ^ 0x0FFF;
    printf("xorv %x %x\n", i, gi);

    i = 0x1234;
    printf("not %d %d %d %d\n", ~i, ~0, ~-1, ~(i ^ i));
    printf("cnot %d\n", ~c);
    printf("lnot %ld %lx\n", ~l, ~m);

    printf("shl %x %x %x %d %d\n", i << 1, i << 4, i << 8, i << 15, i << 16);
    n = -100;
    printf("sshr %d %d %d %d %d\n", n >> 1, n >> 3, n >> 8, n >> 15, n << 2);
    printf("shr %x %x\n", i >> 4, i >> 9);
    c = 200;
    printf("cshift %d %d %d %d\n", c >> 1, c << 1, c << 8, c >> 7);
    printf("lshl %lx %lx %ld\n", l << 4, l << 12, l << 31);
    m = -100000;
    printf("lshr %lx %ld %ld %ld %ld\n", l >> 8, m >> 3, m >> 17, m >> 31, m << 3);
    printf("fold %d %d %d %ld\n", 1 << 10, (1 << 3) | 1, 0x40 >> 2, 0x10000 << 4);

    printf("vshl %x %x %x %x %x\n", shl(i, 0), shl(i, 1), shl(i, 7), shl(i, 8), shl(i, 12));
    printf("vshr %d %d %d %d %d\n", shr(-100, 1), shr(-100, 3), shr(-100, 8), shr(-100, 15), shr(30000, 9));
    printf("vlshl %lx %lx %lx\n", lshl(l, 1), lshl(l, 8), lshl(l, 20));
    printf("vlshr %ld %ld %ld %lx\n", lshr(m, 1), lshr(m, 8), lshr(m, 31), lshr(l, 12));
    n = 3;
    c = 200;
    d = 2;
    printf("vchar %d %d %d\n", c >> d, c << n, 1 << c - 190);

    i = 5;
    i <<= 3;
    j = -64;
    j >>= 2;
    l = 3;
    l <<= n;
    gl = -1;
    gl <<= 4;
    gc = 0x81;
    gc >>= 1;
    printf("assign %d %d %ld %ld %d\n", i, j, l, gl, gc);

    printf("prec %d %d %d %d %d\n", 1 + 2 << 3, 6 & 1 << 2, 1 << 2 < 5, 5 ^ 3 & 1, 1 | 6 ^ 3);
    j = 0;
    for (i = 0; i < 16; i++) {
        if ((0x5A5A >> i) & 1) {
            j++;
        }
    }
    printf("bits %d\n", j);

    p = 0xC000;
    printf("ptr %x %x\n", p >> 4, p >> n);
}
