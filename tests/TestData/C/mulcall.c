// Multiplies by constants cc does not make inline (more than 3 signed powers of 2, above 2^7,
// negative, 0), through CMath, with the same answers.

void main() {
    int x;
    long l;

    x = 7;
    printf("int %d %d %d %d %d\n", x * 255, x * 1000, x * -3, x * 0x55, x * 0);
    x = -7;
    printf("neg %d %d %d\n", x * 255, x * -1, x * 1000);
    l = 100000;
    printf("long %ld %ld %ld\n", l * 100, l * 31, l * -1);
}
