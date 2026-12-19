// A ball bounces round a 128 x 64 OLED (the OLED at 0x3C on the I2C header).
// After Wren's OledThing Bounce, twice the size. Any key ends it. The box is
// drawn once; each frame clears the ball where it was and draws it where it
// is.

void main() {
    int x;
    int y;
    int dx;
    int dy;
    long next;
    if (oledBegin() == 0) {
        printf("No OLED at 0x3C\n");
        return;
    }
    printf("Bounce: any key ends it\n");
    x = 20;
    y = 10;
    dx = 2;
    dy = 2;
    oledRect(0, 0, 128, 2, 1);                  // the box
    oledRect(0, 62, 128, 2, 1);
    oledRect(0, 0, 2, 64, 1);
    oledRect(126, 0, 2, 64, 1);
    next = millis();
    while (kbhit() == 0) {
        oledRect(x, y, 6, 6, 1);                // the ball
        oledShow();
        oledRect(x, y, 6, 6, 0);
        x = x + dx;
        y = y + dy;
        if (x <= 2 || x >= 120) {
            dx = 0 - dx;
        }
        if (y <= 2 || y >= 56) {
            dy = 0 - dy;
        }
        next += 20;
        while (millis() < next) {
        }
    }
    getch();
}
