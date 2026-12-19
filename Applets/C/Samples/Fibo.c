// Fibonacci by its recursion (Hopper's Fibo.hs), the same work as
// Benchmarks/Fibo.asm and VM/Samples/Fibo.vma: Fibo(16) = 987, in 3193 calls
// (1596 that call twice and 1597 leaves), 16 deep. As in those, each leaf adds
// its n to one sum, so a call keeps nothing but n. Prints "Fibo (16) = 987".
// Time it with `time fibo`.
int sum;

void fibo(int n) {
    if (n <= 1) {
        sum += n;
        return;
    }
    fibo(n - 1);
    fibo(n - 2);
}

void main() {
    sum = 0;
    fibo(16);
    printf("Fibo (16) = %d\n", sum);
}
