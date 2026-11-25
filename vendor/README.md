# Dobby (vendor)

`src/hooks.mm` uses Dobby for the camera `LateUpdate` interceptor. Everything
else runs without it — build with `-DOCD_HAVE_DOBBY=0` (drop the define) to get
the displaylink-only path.

## build the static lib (macOS, iOS SDK)

```bash
git clone --depth 1 https://github.com/jmpews/Dobby.git vendor/dobby
cmake -S vendor/dobby -B vendor/dobby/build \
  -DCMAKE_SYSTEM_NAME=iOS \
  -DCMAKE_OSX_ARCHITECTURES=arm64 \
  -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_XCODE_ATTRIBUTE_ONLY_ACTIVE_ARCH=NO
cmake --build vendor/dobby/build --config Release
```

Dobby's own README covers the exact target layout; the artifact you want is the
static `libdobby.a`. Stage it:

```bash
mkdir -p vendor/lib vendor/include
cp vendor/dobby/build/**/libdobby.a vendor/lib/libdobby.a
cp vendor/dobby/include/dobby.h vendor/include/dobby.h
```

## unsigned builds

Dobby needs no jailbreak and no substrate at runtime. Inline patching works on
a normally signed app; on iOS 14+ it needs only the `allow-jit`-free code path
Dobby already uses (mprotect + memcpy). If the hook returns non-zero, the page
was not writable — usually a hardened target, log `[OCD]` to confirm.
