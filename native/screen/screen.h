// This computer's screen for a linked phone: capture, VP9 encoding, mouse and keyboard.
// A plain C interface (used from lib/core/pc_screen.dart through dart:ffi) over one Source per
// system: x11.cc, wayland.cc (its own library, so X11 systems don't need PipeWire) and win.cc.
#pragma once
#include <stdint.h>

#include <atomic>
#include <string>
#include <vector>

#ifdef _WIN32
#define FLS_API extern "C" __declspec(dllexport)
#else
#define FLS_API extern "C" __attribute__((visibility("default")))
#endif

struct Frame {
  const uint8_t* data = nullptr;
  int stride = 0, w = 0, h = 0;
  bool rgb = false;  // red first; blue first otherwise
};

class Source {
 public:
  virtual ~Source() {}
  // Gets ready, asking the person where the system wants that. Runs on the capture thread, like
  // grab() and close(). False: error says why.
  virtual bool open(const std::atomic<bool>& run) = 0;
  // The picture now. False when nothing changed since the last one (frame is still valid then).
  virtual bool grab(Frame* f) = 0;
  virtual void close() {}
  virtual int screens() { return 1; }
  virtual void select(int) {}
  // Input, from the app's main thread. Positions are 0..65535 across the chosen screen.
  virtual void move(int x, int y) = 0;
  virtual void button(int b, bool down) = 0;  // 1 left, 2 middle, 3 right
  virtual void wheel(int dx, int dy) = 0;     // 120 is one notch; up and left are positive
  virtual void key(uint32_t keysym, bool down) = 0;
  virtual void text(uint32_t codepoint) = 0;
  std::string error;
  std::string token;  // Wayland: remembers the person's answer for next time
};

Source* make_source(bool wayland, const char* token);
