// Multiplies by constants: shifts, adds and subtracts for a constant of at most 3 signed powers
// of 2 (up to 2^7 for an int, 2^4 for a long), a call to CMath for the others; C's wrap-around
// for int either way. This program has no other * / %, so it needs no CMath only if every
// multiply below is made inline: the ones that are not are in mulcall.c.

const int ten = 10;

int g;

int scale(int v) {
    return v * 100;
}

int twice(int v) {
    int r;
    if (v > 0) {
        r = twice(v - 1) * 3;   // in a frame (recursive)
        return r;
    }
    return 1;
}

void main() {
    int x;
    int y;
    long l;
    char c;

    x = 7;
    printf("int %d %d %d %d %d", x * 3, x * 5, 6 * x, x * 7, x * 10);
    printf(" %d %d %d\n", x * 100, x * ten, 1 * x);
    x = -7;
    printf("neg %d %d %d %d\n", x * 3, x * 10, x * 100, x * 15);
    x = 1000;
    printf("wrap %d %d %d", x * 100, x * 33, x * 127);
    x = -32768;
    printf(" %d %d\n", x * 3, x * 5);
    c = 200;
    y = c * 10;
    g = 12;
    g = g * 9;
    printf("char %d glob %d %d %d\n", y, g, scale(3), twice(4));
    l = 100000;
    printf("long %ld %ld %ld", l * 3, l * 10, l * 7);
    l = -100000;
    printf(" %ld %ld\n", l * 5, l * 9);
    l = 1000000000;
    printf("lwrap %ld\n", l * 10);
}
