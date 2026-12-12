// The Mandelbrot set in floating point on a 128 x 64 OLED (oledBegin ...): each point is
// iterated z = z * z + c up to 24 times; a point that never escapes is drawn. The picture
// fills in a band of 8 rows at a time, then the time is printed. Any key stops it.
const int width = 128;
const int height = 64;
const int maxIter = 24;

void main() {
    int px;
    int py;
    int n;
    float cx;
    float cy;
    float zx;
    float zy;
    float xx;
    float yy;
    long start;

    if (oledBegin() == 0) {
        printf("No OLED on the I2C header\n");
        return;
    }
    oledClear();
    oledShow();
    start = millis();
    for (py = 0; py < height; py++) {
        cy = (py - 32) * 0.0390625;          // -1.25 .. 1.25 over 64 rows
        for (px = 0; px < width; px++) {
            cx = px * 0.0234375 - 2.1;       // -2.1 .. 0.9 over 128 columns
            zx = 0.0;
            zy = 0.0;
            n = 0;
            while (n < maxIter) {
                xx = zx * zx;
                yy = zy * zy;
                if (xx + yy > 4.0) {
                    break;
                }
                zy = 2.0 * zx * zy + cy;
                zx = xx - yy + cx;
                n++;
            }
            if (n == maxIter) {
                oledPixel(px, py, 1);
            }
        }
        if (py % 8 == 7) {
            oledShow();
            if (kbhit()) {
                getch();
                printf("Stopped\n");
                return;
            }
        }
    }
    printf("%ld ms\n", millis() - start);
}
