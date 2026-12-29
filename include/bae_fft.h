/* SPDX-License-Identifier: MPL-2.0 */
/* One C header for the FFT pilot. A Rust library and a Blood library both export this. */
#ifndef BAE_FFT_H
#define BAE_FFT_H

#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* In-place radix-2 FFT. re_len and im_len must match and be a power of two, at least 2.
   Any other length leaves both buffers unchanged. */
void bae_fft_f64(double *re, size_t re_len, double *im, size_t im_len);

#ifdef __cplusplus
}
#endif

#endif
