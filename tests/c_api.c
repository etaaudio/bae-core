// SPDX-License-Identifier: MPL-2.0
// Loads the built library as ETA Player does, at run time, and drives it through the C headers.
//   cc -Iinclude tests/c_api.c -o c_api && ./c_api target/release/libbae_ffi.dylib
#include "bae_addon.h"
#include <math.h>
#include <stdio.h>
#include <string.h>
#ifdef _WIN32
#include <windows.h>
#define OPEN(p) (void *)LoadLibraryA(p)
#define SYM(h, n) (void *)GetProcAddress((HMODULE)(h), n)
#else
#include <dlfcn.h>
#define OPEN(p) dlopen(p, RTLD_NOW | RTLD_LOCAL)
#define SYM(h, n) dlsym(h, n)
#endif

#define CHECK(c) do { if (!(c)) { fprintf(stderr, "FAIL line %d: %s\n", __LINE__, #c); return 1; } } while (0)
#define LOAD(n) typeof(&n) p_##n = (typeof(&n))SYM(lib, #n); CHECK(p_##n)

int main(int argc, char **argv) {
    CHECK(argc == 2);
    void *lib = OPEN(argv[1]);
    CHECK(lib);
    LOAD(bae_addon_api); LOAD(bae_settings_default); LOAD(bae_preset_parse); LOAD(bae_preset_format);
    LOAD(bae_dsp_new); LOAD(bae_dsp_set); LOAD(bae_dsp_process); LOAD(bae_dsp_free);
    CHECK(p_bae_addon_api() == BAE_ADDON_API);

    bae_settings s;
    char msg[256], link[1024];
    CHECK(p_bae_preset_parse("#v=1&n=Late&tube=300b&td=3&xf=strong&bm=1", &s, msg, sizeof msg) >= 0);
    CHECK(s.feed == BAE_FEED_STRONG);
    s.feed = BAE_FEED_OFF;   // as ETA Player does
    CHECK(p_bae_preset_format(&s, link, sizeof link) > 0 && !strstr(link, "xf="));

    Dsp *d = p_bae_dsp_new(48000.0f, &s);
    CHECK(d);
    float l[4096], r[4096];
    for (int i = 0; i < 4096; i++) { l[i] = 0.5f * sinf(i * 0.05f); r[i] = 0.0f; }
    p_bae_dsp_process(d, l, r, 4096);
    for (int i = 0; i < 4096; i++) CHECK(isfinite(l[i]) && fabsf(l[i]) < 1.0f && r[i] == 0.0f);
    p_bae_settings_default(&s);
    CHECK(p_bae_dsp_set(d, 48000.0f, &s) == 0);
    s.harm_kind = 9;
    CHECK(p_bae_dsp_set(d, 48000.0f, &s) == -1);
    p_bae_dsp_free(d);
    puts("ok: C API through the loaded library");
    return 0;
}
