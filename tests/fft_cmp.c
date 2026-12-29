/* SPDX-License-Identifier: MPL-2.0 */
/* Compares two fft_host output files. usage: fft_cmp <rust.bin> <blood.bin> <limit> */
#include <math.h>
#include <stdio.h>
#include <stdlib.h>

enum { N = 16384 };

int main(int argc, char **argv) {
    if (argc != 4) { fprintf(stderr, "usage: fft_cmp <a.bin> <b.bin> <limit>\n"); return 2; }
    double limit = atof(argv[3]);
    FILE *a = fopen(argv[1], "rb");
    FILE *b = fopen(argv[2], "rb");
    if (!a || !b) { perror("open"); return 1; }
    double worst = 0;
    for (int i = 0; i < 2 * N; i++) {
        double x, y;
        if (fread(&x, sizeof x, 1, a) != 1 || fread(&y, sizeof y, 1, b) != 1) {
            fprintf(stderr, "short output\n");
            return 1;
        }
        double d = fabs(x - y);
        if (d > worst) worst = d;
    }
    fclose(a);
    fclose(b);
    printf("worst abs diff %.17g limit %.17g\n", worst, limit);
    return worst > limit ? 1 : 0;
}
