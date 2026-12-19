// Blink the LED on pin 0: one second on, one second off, as
// VM/Samples/Blink.vma and Benchmarks/Blink.asm do. Any key, Ctrl+C or the NMI
// button stops it.
const int LED = 0;
const int OUTPUT = 1;

void main() {
    pinMode(LED, OUTPUT);
    while (kbhit() == 0) {
        digitalWrite(LED, 1);
        delay(1000);
        digitalWrite(LED, 0);
        delay(1000);
    }
    getch();
    printf("Stopped\n");
}
