/* SPDX-License-Identifier: MPL-2.0 */
#define _POSIX_C_SOURCE 200809L
/* Links one bae_fft library through include/bae_fft.h, checks a fixture, and times one 16384-point sample.
   usage: fft_host <out.bin>
   The fixture is a made-up buffer from a fixed seed. No audio file is read.
   Build with -DBAE_FFT_BLOOD to enter the Blood runtime and fail if blood_last_trap_code is not 0. */
#include "bae_fft.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef BAE_FFT_BLOOD
#include <stdint.h>
extern int32_t blood_thread_enter(void);
extern void blood_thread_leave(void);
extern int32_t blood_last_trap_code(void);
#endif
#ifdef _WIN32
#include <windows.h>
static double now_ns(void) {
    LARGE_INTEGER freq, now;
    QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&now);
    return (double)now.QuadPart * 1e9 / (double)freq.QuadPart;
}
#else
#include <time.h>
static double now_ns(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (double)t.tv_sec * 1e9 + (double)t.tv_nsec;
}
#endif

enum { N = 16384 };

static void fill(double *re, double *im, unsigned seed) {
    for (int i = 0; i < N; i++) {
        seed = seed * 1664525u + 1013904223u;
        re[i] = (double)(int)seed / 2147483648.0;
        seed = seed * 1664525u + 1013904223u;
        im[i] = (double)(int)seed / 2147483648.0;
    }
}

static int denormal_survives(void) {
    volatile double tiny = 1e-320;
    volatile double out = tiny * 1.0;
    return out != 0.0;
}

#ifdef BAE_FFT_BLOOD
static int trap_clear(const char *where) {
    int32_t code = blood_last_trap_code();
    if (code != 0) {
        fprintf(stderr, "Blood trap %d after %s\n", (int)code, where);
        return 0;
    }
    return 1;
}

static void fft_checked(double *re, size_t re_len, double *im, size_t im_len, const char *where) {
    bae_fft_f64(re, re_len, im, im_len);
    if (!trap_clear(where)) exit(1);
}
#else
static void fft_checked(double *re, size_t re_len, double *im, size_t im_len, const char *where) {
    (void)where;
    bae_fft_f64(re, re_len, im, im_len);
}
#endif

int main(int argc, char **argv) {
    if (argc != 2) { fprintf(stderr, "usage: fft_host <out.bin>\n"); return 2; }

#ifdef BAE_FFT_BLOOD
    if (blood_thread_enter() != 0) {
        fprintf(stderr, "blood_thread_enter failed\n");
        return 1;
    }
#endif

    printf("denormal %s\n", denormal_survives() ? "survive" : "flushed");

    double impulse_re[8] = {1, 0, 0, 0, 0, 0, 0, 0};
    double impulse_im[8] = {0};
    fft_checked(impulse_re, 8, impulse_im, 8, "impulse");
    for (int i = 0; i < 8; i++) {
        if (fabs(impulse_re[i] - 1.0) > 1e-12 || fabs(impulse_im[i]) > 1e-12) {
            fprintf(stderr, "impulse bin %d: %.17g %.17g\n", i, impulse_re[i], impulse_im[i]);
            return 1;
        }
    }

    double *re = calloc(N, sizeof(double));
    double *im = calloc(N, sizeof(double));
    double *src_re = calloc(N, sizeof(double));
    double *src_im = calloc(N, sizeof(double));
    if (!re || !im || !src_re || !src_im) return 1;
    fill(src_re, src_im, 7);

    for (int i = 0; i < 20; i++) {
        memcpy(re, src_re, N * sizeof(double));
        memcpy(im, src_im, N * sizeof(double));
        fft_checked(re, N, im, N, "warmup");
    }
    double t0 = now_ns();
    for (int i = 0; i < 40; i++) {
        memcpy(re, src_re, N * sizeof(double));
        memcpy(im, src_im, N * sizeof(double));
        fft_checked(re, N, im, N, "sample");
    }
    double ns = (now_ns() - t0) / 40.0;

    double energy = 0;
    for (int i = 0; i < N; i++) energy += re[i] * re[i] + im[i] * im[i];
    if (!(energy > 1.0)) { fprintf(stderr, "fft output energy %.6g\n", energy); return 1; }

    FILE *out = fopen(argv[1], "wb");
    if (!out) { perror(argv[1]); return 1; }
    if (fwrite(re, sizeof(double), N, out) != N || fwrite(im, sizeof(double), N, out) != N) return 1;
    fclose(out);
    printf("fft16384 %.0f ns energy %.6f\n", ns, energy);

    free(re); free(im); free(src_re); free(src_im);
#ifdef BAE_FFT_BLOOD
    blood_thread_leave();
#endif
    return 0;
}
