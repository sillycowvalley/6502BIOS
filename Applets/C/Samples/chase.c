// One lamp runs along the sixteen lines of the v3 board's GPIO card and back,
// as Commands/chase.asm does: line n is pin 16 + n. Any key stops it.
const int FIRST = 16;
const int LAST = 31;
const int OUTPUT = 1;

void main() {
    int pin;
    int step = 1;
    for (pin = FIRST; pin <= LAST; pin++) {
        digitalWrite(pin, 0);
        pinMode(pin, OUTPUT);
    }
    pin = FIRST;
    while (kbhit() == 0) {
        digitalWrite(pin, 1);
        delay(30);
        digitalWrite(pin, 0);
        if (pin == LAST) step = -1;
        if (pin == FIRST) step = 1;
        pin = pin + step;
    }
    getch();
}
