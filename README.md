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
`packaging/mac-sign.sh` signs with ETA's key on the Mac that has it, else ad hoc.

The safety tests (`src/safety.rs`) check what could make an amp protect itself or hurt a speaker: DC and sound
below 20 Hz, peaks, a thump when a setting changes, start and stop, bad input. As a table:
`cargo test --release safety_table -- --ignored --nocapture`.

## The C API

[`include/bae_ffi.h`](include/bae_ffi.h): settings (`bae_settings`), a `Dsp` per sample rate, processing in place
(real-time safe), preset links. [`include/bae_addon.h`](include/bae_addon.h) adds `bae_addon_api()`. A player calls
it first and unloads a library whose number it doesn't know.

BAE's crossfeed is one setting, `feed`. ETA Player keeps its own crossfeed, so it sets `feed` to `BAE_FEED_OFF` in
every `bae_settings` it hands over, also after reading a preset link. With that, nothing reaches the other channel
(`crossfeed_off_keeps_the_channels_apart` in `src/lib.rs`).

## Releases

A `v*` tag builds and tests both libraries and attaches them to the release, with the headers, `SHA256SUMS` and
`SHA256SUMS.sig`. `SHA256SUMS.sig` is ETA's signature of `SHA256SUMS`: codesign's detached signature, made on the Mac
that has ETA's key, with the key that signs the dylib. A player checks it before loading: the signature, the signer's
certificate fingerprint, then each file's SHA-256. `packaging/verify.sh` does the same with openssl and describes the
format; on a Mac, `codesign -v --detached SHA256SUMS.sig SHA256SUMS` checks the signature too. 0.x releases and tags
with a `-` are prereleases. Releases are made on our own Mac (self-hosted, `eta-mac`), where the key is.

The same files are also published to [eta-addons](https://github.com/etaaudio/eta-addons), the public repository of
add-on binaries, as the release `bae-core-v<version>`. `.github/workflows/publish-addon.yml` is reusable: another
add-on calls it with its name, version and an artifact holding its files, SHA256SUMS and SHA256SUMS.sig.

CI's job on our own Mac runs only when the repository variable `ETA_MAC` is `true`: set it once an `eta-mac` runner
is registered for bae-core. Until then GitHub's Mac runs the same build and tests.

## License

[MPL-2.0](LICENSE).
