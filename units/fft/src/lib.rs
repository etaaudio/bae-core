// SPDX-License-Identifier: MPL-2.0
#![allow(clippy::missing_safety_doc)]

#[path = "../../../src/fft.rs"]
mod fft;

#[no_mangle]
pub unsafe extern "C" fn bae_fft_f64(re: *mut f64, re_len: usize, im: *mut f64, im_len: usize) {
    if re.is_null() || im.is_null() || re_len != im_len || re_len < 2 || !re_len.is_power_of_two() {
        return;
    }
    fft::fft(
        std::slice::from_raw_parts_mut(re, re_len),
        std::slice::from_raw_parts_mut(im, im_len),
    );
}
