# bae-core

BAE's tone controls as a library with a C interface: the BAE add-on for ETA Player. ETA Player loads it into the
process that plays the audio and runs every BAE Tone effect there: B-Mode, Harmonics, the Saturator, Convolution,
gain and the peak guard. It also reads and writes BAE's preset links.

It started as `bae-ffi` in [BAE Sender](https://github.com/etaaudio/bae-sender), which linked it statically; this
repository carries its history.

## Build

Rust (stable), through [rustup](https://rustup.rs).

```sh
cargo test --release                  # every test, the safety tests among them
cargo build --release                 # target/release: the dynamic library, and the static one
sh packaging/mac-build.sh             # dist/libbae_ffi.dylib: arm64 and x86_64, signed
sh tests/run.sh dist/libbae_ffi.dylib # the tests, then the C API through the built library
```

On Windows `cargo build --release` gives `target/release/bae_ffi.dll` (x64), with its C runtime built in.
`packaging/mac-sign.sh` signs with ETA's key where it is there, else ad hoc.

The safety tests (`src/safety.rs`) check what could make an amp protect itself or hurt a speaker: DC and sound
below 20 Hz, peaks, a thump when a setting changes, start and stop, bad input. As a table:
`cargo test --release safety_table -- --ignored --nocapture`.

## FFT pilot

`src/fft.rs` is the alias test's FFT. `include/bae_fft.h` is the C header. `units/fft` builds the Rust library, and `units/fft/blood` builds the Blood library. Both export `bae_fft_f64`.

```sh
BLOOD=1 sh tests/fft_ab.sh
```

The script links a C host to each library, checks an impulse, and compares a 16384-point result within 1e-9. It interleaves six timed samples and prints whether a denormal multiply survives. On an Intel Mac, `BLOOD=skip` runs the Rust side only: Intel Macs ship the Rust copy, and Blood 0.0.26 has no Intel Mac compiler. Apple Silicon uses the Blood 0.0.26 macos-arm64 compiler.

## The C API

[`include/bae_ffi.h`](include/bae_ffi.h): settings (`bae_settings`), a `Dsp` per sample rate, processing in place
(real-time safe), preset links. [`include/bae_addon.h`](include/bae_addon.h) adds `bae_addon_api()`. A player calls
it first and unloads a library whose number it doesn't know.

BAE's crossfeed is one setting, `feed`. ETA Player keeps its own crossfeed, so it sets `feed` to `BAE_FEED_OFF` in
every `bae_settings` it hands over, also after reading a preset link. With that, nothing reaches the other channel
(`crossfeed_off_keeps_the_channels_apart` in `src/lib.rs`).

## Releases

A `v*` tag builds and tests both libraries and attaches them to the release, with the headers, `SHA256SUMS` and
`SHA256SUMS.sig`. `SHA256SUMS.sig` is ETA's signature of `SHA256SUMS`: codesign's detached signature, made with
the key that signs the dylib. A player checks it before loading: the signature, the signer's
certificate fingerprint, then each file's SHA-256. `packaging/verify.sh` does the same with openssl and describes the
format; on a Mac, `codesign -v --detached SHA256SUMS.sig SHA256SUMS` checks the signature too. 0.x releases and tags
with a `-` are prereleases. Releases are signed on GitHub's Mac with the certificate
"ETA Audio 2026" (SHA-256 `3bf312677969d1552de01a6341ffdbeb2ac89a6821451bf5670aa0bed01bc8eb`), from the secrets
`ETA_SIGNING_P12` and `ETA_SIGNING_P12_PASSWORD`. Started by hand or by a pull request, the Release workflow is a dry run and publishes nothing.

The same files are also published to [eta-addons](https://github.com/etaaudio/eta-addons), the public repository of
add-on binaries, as the release `bae-core-v<version>`. `.github/workflows/publish-addon.yml` is reusable: another
add-on calls it with its name, version and an artifact holding its files, SHA256SUMS and SHA256SUMS.sig.

CI's Mac tests run on GitHub's Mac, with an ad hoc signature.

## License

[MPL-2.0](LICENSE).
