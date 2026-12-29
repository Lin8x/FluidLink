// Runs the screen library the way the app does and keeps what it sends: run <library> <out.ivf>
// [token]. With Wayland; scripts/test-wayland.sh plays the desktop.
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <unistd.h>

#include <atomic>
#include <string>

using Callback = void (*)(int32_t, uint8_t*, int32_t, int32_t, int32_t);
static void* lib;
template <class F>
static F fn(const char* n) {
  auto f = reinterpret_cast<F>(dlsym(lib, n));
  if (f == nullptr) {
    printf("missing %s\n", n);
    _exit(1);
  }
  return f;
}

static FILE* out;
static std::atomic<int> frames{0}, ended{0};

static void got(int32_t kind, uint8_t* data, int32_t len, int32_t a, int32_t b) {
  if (kind == 0) {
    const uint32_t n = uint32_t(len);
    const uint64_t at = uint64_t(frames);
    fwrite(&n, 4, 1, out);
    fwrite(&at, 8, 1, out);
    fwrite(data, 1, size_t(len), out);
    if (++frames == 1) printf("first frame, full %d\n", a);
    fn<void (*)(int32_t)>("fls_ack")(b);
  } else {
    printf("%s %.*s\n", kind == 1 ? "info" : "ended", len, reinterpret_cast<char*>(data));
    if (kind == 2) ended = 1;
  }
  fflush(stdout);
  fn<void (*)(uint8_t*)>("fls_free")(data);
}

int main(int argc, char** argv) {
  lib = dlopen(argv[1], RTLD_NOW);
  if (lib == nullptr) {
    printf("%s\n", dlerror());
    return 1;
  }
  out = fopen(argv[2], "wb");
  uint8_t h[32] = {'D', 'K', 'I', 'F', 0, 0, 32, 0, 'V', 'P', '9', '0', 0, 5, 32, 3, 30, 0, 0, 0, 1};
  fwrite(h, 1, 32, out);
  fn<void (*)(int32_t, int32_t, int32_t, int32_t, const char*, Callback)>("fls_start")(1, 1920, 6000, 30, argc > 3 ? argv[3] : "", got);
  for (int i = 0; i < 150 && frames < 40 && !ended; i++) usleep(100000);
  fn<void (*)(int32_t, int32_t)>("fls_move")(65535, 65535);
  fn<void (*)(int32_t, int32_t)>("fls_button")(1, 1);
  fn<void (*)(int32_t, int32_t)>("fls_button")(1, 0);
  fn<void (*)(int32_t, int32_t)>("fls_button")(3, 1);  // left down: has to be let go at the end
  fn<void (*)(int32_t, int32_t)>("fls_wheel")(0, -240);
  fn<void (*)(uint32_t, int32_t)>("fls_key")(0xffe3, 1);  // Ctrl, also left down
  fn<void (*)(uint32_t)>("fls_text")(0x20ac);
  usleep(300000);
  fn<void (*)()>("fls_stop")();
  usleep(300000);
  fclose(out);
  printf("frames %d\n", int(frames));
  return frames >= 40 ? 0 : 1;
}
