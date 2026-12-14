// The Prime Number Cruncher: Interface Age, June 1980. N to 1000, K to 500, 60,195 trials.
// The same work as Benchmarks/Crunch.asm and VM/Samples/Crunch.vma: prints "Starting:", 1 and
// the 168 primes to 997, "Finished." and the time in ms. Whole numbers, which the magazine
// allowed: L = N / K, and "M > L" is "L times K is short of N".
void main() {
    int n;
    int k;
    int l;
    int composite;
    long start;

    start = millis();
    printf("Starting:\n");
    for (n = 1; n <= 1000; n++) {
        composite = 0;
        for (k = 2; k <= 500; k++) {
            l = n / k;
            if (l == 0) {
                break;
            }
            if (l != 1) {
                if (l * k == n) {
                    composite = 1;
                    break;
                }
            }
        }
        if (composite == 0) {
            printf("%d ", n);
        }
    }
    printf("%c\nFinished.\n", 7);
    printf("%ld ms\n", millis() - start);
}
