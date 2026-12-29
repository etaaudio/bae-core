// SPDX-License-Identifier: MPL-2.0
// Radix-2 FFT used by the alias test. The same function is the pilot unit behind include/bae_fft.h.
use std::f64::consts::PI;

pub fn fft(re: &mut [f64], im: &mut [f64]) {
    let n = re.len();
    let mut j = 0;
    for i in 1..n {
        let mut b = n >> 1;
        while j & b != 0 { j ^= b; b >>= 1 }
        j |= b;
        if i < j { re.swap(i, j); im.swap(i, j) }
    }
    let mut len = 2;
    while len <= n {
        let w = -2.0 * PI / len as f64;
        for k in 0..len / 2 {
            let (s, c) = (w * k as f64).sin_cos();
            for a in (k..n).step_by(len) {
                let b = a + len / 2;
                let (r, i) = (re[b] * c - im[b] * s, re[b] * s + im[b] * c);
                (re[b], im[b]) = (re[a] - r, im[a] - i);
                re[a] += r;
                im[a] += i;
            }
        }
        len <<= 1;
    }
}
