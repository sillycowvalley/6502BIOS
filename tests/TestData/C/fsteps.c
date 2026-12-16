// cc's test of ++ and -- on floats whose value is not used (f = f + 1.0) and of double, the
// same type as float (tests/Hopper6502.Bios.Tests/CcTests.cs): a local, a global, a parameter,
// a for's next, under an if; ints beside them as before.
float g;

double twice(double x) {
    x++;
    return x + x;
}

void main() {
    double f;
    float h;
    int i;

    f = 1.5;
    f++;
    printf("inc %.2f\n", f);
    f--;
    f--;
    printf("dec %.2f\n", f);
    g = -2.0;
    g++;
    printf("global %.2f twice %.2f\n", g, twice(g));
    h = 0.0;
    for (i = 0; i < 4; i++) {
        h++;
    }
    printf("loop %.2f %d\n", h, i);
    for (h = 0.5; h < 3.0; h++) {
        printf("%.1f ", h);
    }
    printf("next\n");
    if (h > 1.0) h--;
    printf("if %.2f\n", h);
}
