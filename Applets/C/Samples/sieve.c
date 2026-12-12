// The BYTE sieve: Jim Gilbreath, BYTE, September 1981. 8191 flags, 10 iterations.
// The same work as Benchmarks/Sieve.asm and VM/Samples/Sieve.vma: prints "1899 primes" and the time in ms.
const int size = 8190;

void main() {
    char* flags;
    int iter;
    int count;
    int i;
    int k;
    int prime;
    long start;

    flags = malloc(size + 1);
    if (flags == 0) {
        printf("Not enough memory\n");
        return;
    }
    printf("10 iterations\n");
    start = millis();
    for (iter = 1; iter <= 10; iter++) {
        count = 0;
        for (i = 0; i <= size; i++) {
            flags[i] = 1;
        }
        for (i = 0; i <= size; i++) {
            if (flags[i]) {
                prime = i + i + 3;
                k = i + prime;
                while (k <= size) {
                    flags[k] = 0;
                    k += prime;
                }
                count++;
            }
        }
    }
    printf("\n%d primes\n", count);
    printf("%ld ms\n", millis() - start);
    free(flags);
}
