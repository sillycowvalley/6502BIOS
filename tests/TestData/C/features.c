// cca's feature test (tests/Hopper6502.Bios.Tests/CcaTests.cs): each line prints what it checks.
const int ten = 10;
const long big = 100000;
const char* greeting = "hi";
const char* bytes = { 'o', 'k', 0x00 };
int counter;
char flag;
long total;

int add(int a, int b) {
    return a + b;
}

long scale(long v, char by) {
    return v * by;
}

char upper(char c) {
    if (c >= 'a' && c <= 'z') {
        return c - 32;
    }
    return c;
}

void count(int n) {
    while (n > 0) {
        counter++;
        n--;
    }
}

int sign(int v) {
    if (v < 0) {
        return -1;
    }
    if (v == 0) {
        return 0;
    }
    return 1;
}

void main() {
    int i;
    int j = 7;
    char* buffer;
    long l;
    char c;

    printf("add %d\n", add(3, 4));
    printf("neg %d\n", add(-5, 2));
    printf("nest %d\n", add(add(1, 2), add(3, add(4, 5))));
    printf("fold %d %d\n", (2 + 3) * 4 - 6 / 2, 100 % 7 | 0x10 & 0xFF);
    printf("scale %ld\n", scale(big, 3));
    printf("upper %c%c\n", upper('a'), upper('Z'));
    counter = 0;
    count(ten);
    printf("count %d\n", counter);
    printf("sign %d %d %d\n", sign(-9), sign(0), sign(300));
    printf("const %s %s\n", greeting, bytes);
    printf("hex %x %04X %lx\n", 255, 0x1F, big);
    printf("mul %d div %d mod %d\n", j * 6, 100 / j, 100 % j);
    printf("ldiv %ld\n", big / 7);

    i = 0;
    j = 0;
    while (i < 10) {
        i++;
        if (i == 3 || i == 5) {
            continue;
        }
        if (i > 8) {
            break;
        }
        j += i;
    }
    printf("while %d %d\n", i, j);
    j = 0;
    for (i = 0; i < 10; i++) {
        if (i == 2 || i == 7) {
            continue;
        }
        j += i;
    }
    printf("for continue %d %d\n", i, j);

    buffer = malloc(16);
    for (i = 0; i < 15; i++) {
        buffer[i] = 'a' + i;
    }
    buffer[15] = 0;
    printf("buffer %s\n", buffer);
    c = buffer[2];
    printf("char %c %d\n", c, c + 1);
    free(buffer);

    flag = 1;
    total = 0;
    for (i = 1; i <= 100; i++) {
        total += i;
    }
    if (flag && total == 5050) {
        printf("total %ld\n", total);
    }
    l = -1;
    if (l < 0 && j != 0) {
        printf("long neg %ld\n", l);
    }
    i = 32767;
    i++;
    printf("wrap %d\n", i);
    j = (i < 0) + (3 > 2) + (2 >= 2) + (1 <= 0);
    printf("compare %d\n", j);
    printf("percent 100%%\n");

    buffer = malloc(8);
    c = 3;
    buffer[0] = 'p';
    buffer[c] = 'q';
    buffer[1] = buffer[0] + 1;
    buffer[2] = 'r';
    buffer[4] = 0;
    printf("index %s %c%c\n", buffer, buffer[c], buffer[1]);
    free(buffer);

    i = 256;
    i -= 1;
    l = 65536;
    l = l - 1;
    j = 0;
    j = j - 1;
    printf("dec %d %ld %d\n", i, l, j);
    j = -3;
    l = -5;
    printf("shift %d %d %ld\n", j * 8, 2 * (j + 1), l * 4);
    i = -100;
    j = 7;
    printf("sdiv %d %d %d %d\n", i / j, i % j, 100 / (0 - j), 300 / j);
    i = 1000;
    j = 300;
    printf("wdiv %d %d\n", i / j, i % j);
    i = -12;
    j = -11;
    printf("smul %d %d\n", i * j, 255 * (j + 266));
    l = 123456;
    total = 1000;
    printf("lmul %ld %ld %ld\n", l * total, l * -7, total * total * total);
    l = -1000000;
    total = 7;
    printf("ldiv %ld %ld %ld\n", l / total, l % total, l / 300000);
    total = 65536 * 3 + 5;
    printf("lbig %ld %ld\n", l / total, l % total);
}
