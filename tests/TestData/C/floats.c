// cc's float test (tests/Hopper6502.Bios.Tests/CcTests.cs): each line prints what it checks.
const float half = 0.5;
float total;

float square(float x) {
    return x * x;
}

float average(int a, long b, float c) {
    return (a + b + c) / 3.0;
}

void main() {
    float x;
    float y;
    int i;
    long l;
    char c;

    x = 1.5;
    y = 2.25;
    printf("add %.2f sub %.2f mul %.4f div %.4f\n", x + y, x - y, x * y, y / x);
    printf("neg %.1f %.1f\n", -x, -2.5);
    printf("const %.3f square %.2f\n", half, square(3.0));
    printf("avg %.3f\n", average(1, 2, 3.5));
    i = 7;
    x = i;
    l = 100000;
    y = l;
    printf("from %.1f %.1f %.1f\n", x, y, 3);
    x = 9.99;
    i = x;
    l = -x * 1000.0;
    c = 65.7;
    printf("to %d %ld %c\n", i, l, c);
    printf("mixed %.2f %.2f\n", i + 0.25, 2 * x);
    total = 0.0;
    for (i = 1; i <= 10; i++) {
        total = total + 0.1;
    }
    printf("sum %.4f\n", total);
    x = 0.75;
    y = 1.25;
    if (x < y && y > x && x <= 0.75 && y >= 1.25 && x != y) {
        printf("compare ok\n");
    }
    if (x == 0.75) {
        printf("equal ok\n");
    }
    printf("%f %.0f\n", 3.14159265, 2.6);
}
