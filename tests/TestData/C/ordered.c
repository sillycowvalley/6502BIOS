// Pointer loops tested in order (steps other than 1): up and down, <, <=, >, >=, constant and
// variable steps, the step last or not, v read in the loop and after it. The bounds put the end
// on every byte of a page, so some loops cross pages and some end exactly on a page's first or
// last byte. CcTests.OrderedLoops works out what it prints.
void main() {
    char* a;
    int b;
    int k;
    int s;
    int n;
    int t;
    int c;
    a = malloc(700);
    for (k = 0; k < 700; k++) {
        a[k] = 0;
    }
    n = 0;
    t = 0;
    for (b = 0; b < 600; b++) {
        for (s = 2; s < 12; s += 3) {
            k = 1;
            while (k <= b) {            // up, <=, a variable step, last
                a[k] = 1;
                k += s;
            }
            n += k;
            k = 0;
            while (k < b) {             // up, <, the step not last, v read
                a[k] = 2;
                k += s;
                t += k;
            }
            n += k;
            k = b;
            while (k >= 2) {            // down, >=, a variable step, last
                a[k] = 6;
                k -= s;
            }
            n += k;
        }
        for (k = 1; k < b; k += 7) {    // up, <, a constant step: the for's next
            a[k] = 3;
        }
        n += k;
        for (k = b; k >= 3; k -= 5) {   // down, >=, a constant step
            a[k] = 4;
        }
        n += k;
        k = b + 50;
        while (k > 40) {                // down, >, the step not last
            a[k] = 5;
            k -= 6;
            t++;
        }
        n += k;
        for (k = 3; k <= b; k += 256) { // up, <=, a step of a whole page
            a[k] = 7;
        }
        n += k;
    }
    c = 0;
    for (k = 0; k < 700; k++) {
        c = c + c + c + a[k];
    }
    printf("%d %d %d\n", n, t, c);
}
