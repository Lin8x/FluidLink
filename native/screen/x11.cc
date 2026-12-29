// X11: XShm for the picture, XFixes for the pointer, XTest for input. No question is asked.
#include <X11/XKBlib.h>
#include <X11/Xlib.h>
#include <X11/Xutil.h>
#include <X11/extensions/XShm.h>
#include <X11/extensions/XTest.h>
#include <X11/extensions/Xfixes.h>
#include <X11/extensions/Xrandr.h>
#include <X11/keysym.h>
#include <dlfcn.h>
#include <string.h>
#include <sys/ipc.h>
#include <sys/shm.h>
#include <unistd.h>

#include <map>
#include <mutex>

#include "screen.h"

namespace {

Display* mine[2] = {nullptr, nullptr};
XErrorHandler before = nullptr;
bool failed = false;

// Only for the connections here (a screen that just changed its size); GTK keeps its own handling.
int on_error(Display* d, XErrorEvent* e) {
  if (d == mine[0] || d == mine[1]) {
    failed = true;
    return 0;
  }
  return before ? before(d, e) : 0;
}

struct Rect {
  int x, y, w, h;
  bool operator==(const Rect& o) const { return x == o.x && y == o.y && w == o.w && h == o.h; }
};

class X11 : public Source {
 public:
  X11() {
    // Input has a connection of its own: it runs on another thread.
    in_ = XOpenDisplay(nullptr);
    mine[1] = in_;
    XErrorHandler old = XSetErrorHandler(on_error);
    if (old != on_error) before = old;
  }

  ~X11() override {
    if (in_ != nullptr) {
      for (int b = 1; b <= 3; b++) {
        if (buttons_ & (1 << b)) XTestFakeButtonEvent(in_, b, False, 0);
      }
      for (const auto& k : held_) XTestFakeKeyEvent(in_, k.second, False, 0);
      for (const auto& k : spare_) {
        KeySym none = NoSymbol;
        XChangeKeyboardMapping(in_, k.second, 1, &none, 1);
      }
      XCloseDisplay(in_);
    }
    mine[1] = nullptr;
  }

  bool open(const std::atomic<bool>&) override {
    d_ = XOpenDisplay(nullptr);
    mine[0] = d_;
    int a, b;
    if (d_ == nullptr || in_ == nullptr || !XShmQueryExtension(d_) || !XTestQueryExtension(d_, &a, &b, &a, &b)) return false;
    root_ = DefaultRootWindow(d_);
    fixes_ = XFixesQueryExtension(d_, &a, &b);
    find();
    return attach();
  }

  void close() override {
    detach();
    if (d_ != nullptr) XCloseDisplay(d_);
    d_ = nullptr;
    mine[0] = nullptr;
  }

  int screens() override { return int(rects_.size()); }

  void select(int i) override {
    std::lock_guard<std::mutex> l(m_);
    at_ = i;
  }

  bool grab(Frame* f) override {
    if (++n_ % 45 == 0) find();
    const Rect r = rect();
    if (!(r == cur_) && !attach()) {
      detach();
      return false;
    }
    if (img_ == nullptr) return false;
    failed = false;
    if (!XShmGetImage(d_, root_, img_, cur_.x, cur_.y, AllPlanes) || failed) {
      find();
      cur_ = {0, 0, 0, 0};  // the screen changed: look again
      return false;
    }
    if (fixes_) pointer();
    const size_t size = size_t(img_->bytes_per_line) * cur_.h;
    const bool changed = last_.size() != size || memcmp(last_.data(), img_->data, size) != 0;
    if (changed) last_.assign(img_->data, img_->data + size);
    f->data = last_.data();
    f->stride = img_->bytes_per_line;
    f->w = cur_.w;
    f->h = cur_.h;
    f->rgb = img_->red_mask == 0xff;
    return changed;
  }

  void move(int x, int y) override {
    const Rect r = rect();
    XTestFakeMotionEvent(in_, -1, r.x + int(int64_t(x) * (r.w - 1) / 65535), r.y + int(int64_t(y) * (r.h - 1) / 65535), 0);
    XFlush(in_);
  }

  void button(int b, bool down) override {
    if (b < 1 || b > 3) return;
    XTestFakeButtonEvent(in_, b, down, 0);
    buttons_ = down ? buttons_ | (1 << b) : buttons_ & ~(1 << b);
    XFlush(in_);
  }

  void wheel(int dx, int dy) override {
    notch(&wy_, dy, 4, 5);
    notch(&wx_, dx, 6, 7);
    XFlush(in_);
  }

  void key(uint32_t sym, bool down) override {
    if (!down) {
      const auto it = held_.find(sym);
      if (it == held_.end()) return;
      XTestFakeKeyEvent(in_, it->second, False, 0);
      held_.erase(it);
    } else {
      bool shift = false;
      const KeyCode c = code(sym, &shift);
      if (c == 0) return;
      held_[sym] = c;
      XTestFakeKeyEvent(in_, c, True, 0);
    }
    XFlush(in_);
  }

  void text(uint32_t cp) override {
    const KeySym sym = cp == '\n' ? XK_Return : cp == '\t' ? XK_Tab : cp < 0x100 ? cp : 0x01000000 | cp;
    bool shift = false;
    const KeyCode c = code(sym, &shift);
    if (c == 0) return;
    XkbStateRec st{};
    XkbGetState(in_, XkbUseCoreKbd, &st);
    // Caps Lock turns letters around.
    KeySym lo, up;
    XConvertCase(sym, &lo, &up);
    if ((st.locked_mods & LockMask) != 0 && lo != up) shift = !shift;
    const bool has = (st.mods & ShiftMask) != 0;
    const KeyCode s = XKeysymToKeycode(in_, XK_Shift_L);
    if (shift != has) XTestFakeKeyEvent(in_, s, shift, 0);
    XTestFakeKeyEvent(in_, c, True, 0);
    XTestFakeKeyEvent(in_, c, False, 0);
    if (shift != has) XTestFakeKeyEvent(in_, s, has, 0);
    XFlush(in_);
  }

 private:
  Rect rect() {
    std::lock_guard<std::mutex> l(m_);
    if (rects_.empty()) return {0, 0, 0, 0};
    return rects_[size_t(at_) < rects_.size() ? at_ : 0];
  }

  void find() {
    std::vector<Rect> v;
    int n = 0;
    if (XRRMonitorInfo* mi = XRRGetMonitors(d_, root_, True, &n)) {
      for (int i = 0; i < n; i++) {
        const Rect r{mi[i].x, mi[i].y, mi[i].width, mi[i].height};
        if (r.w < 16 || r.h < 16) continue;
        if (mi[i].primary) {
          v.insert(v.begin(), r);
        } else {
          v.push_back(r);
        }
      }
      XRRFreeMonitors(mi);
    }
    if (v.empty()) {
      XWindowAttributes a{};
      XGetWindowAttributes(d_, root_, &a);
      v.push_back({0, 0, a.width, a.height});
    }
    std::lock_guard<std::mutex> l(m_);
    rects_ = v;
  }

  bool attach() {
    detach();
    cur_ = rect();
    if (cur_.w < 16) return false;
    const int s = DefaultScreen(d_);
    img_ = XShmCreateImage(d_, DefaultVisual(d_, s), DefaultDepth(d_, s), ZPixmap, nullptr, &shm_, cur_.w, cur_.h);
    if (img_ == nullptr || img_->bits_per_pixel != 32 || img_->green_mask != 0xff00) {
      error = "This screen’s color format isn’t supported";
      return false;
    }
    shm_.shmid = shmget(IPC_PRIVATE, size_t(img_->bytes_per_line) * cur_.h, IPC_CREAT | 0600);
    if (shm_.shmid < 0) return false;
    shm_.shmaddr = img_->data = static_cast<char*>(shmat(shm_.shmid, nullptr, 0));
    shm_.readOnly = False;
    failed = false;
    XShmAttach(d_, &shm_);
    XSync(d_, False);
    shmctl(shm_.shmid, IPC_RMID, nullptr);
    return !failed;
  }

  void detach() {
    if (img_ == nullptr) return;
    if (shm_.shmaddr != nullptr) {
      XShmDetach(d_, &shm_);
      XSync(d_, False);
      shmdt(shm_.shmaddr);
    }
    img_->data = nullptr;
    XDestroyImage(img_);
    img_ = nullptr;
    shm_ = {};
  }

  void pointer() {
    XFixesCursorImage* c = XFixesGetCursorImage(d_);
    if (c == nullptr) return;
    const int x0 = c->x - c->xhot - cur_.x, y0 = c->y - c->yhot - cur_.y;
    for (int y = 0; y < c->height; y++) {
      if (y0 + y < 0 || y0 + y >= cur_.h) continue;
      auto* row = reinterpret_cast<uint32_t*>(img_->data + size_t(y0 + y) * img_->bytes_per_line);
      for (int x = 0; x < c->width; x++) {
        if (x0 + x < 0 || x0 + x >= cur_.w) continue;
        const uint32_t p = uint32_t(c->pixels[y * c->width + x]), a = 255 - (p >> 24), q = row[x0 + x];
        uint32_t o = 0;
        for (int s = 0; s < 24; s += 8) o |= std::min<uint32_t>(255, ((p >> s) & 255) + ((q >> s) & 255) * a / 255) << s;
        row[x0 + x] = o;
      }
    }
    XFree(c);
  }

  void notch(int* sum, int d, int plus, int minus) {
    *sum += d;
    for (int i = 0; i < 20 && abs(*sum) >= 120; i++) {
      const int b = *sum > 0 ? plus : minus;
      XTestFakeButtonEvent(in_, b, True, 0);
      XTestFakeButtonEvent(in_, b, False, 0);
      *sum += *sum > 0 ? -120 : 120;
    }
  }

  // The key for a symbol on the keyboard layout in use, or a free key that gets it for now.
  KeyCode code(KeySym sym, bool* shift) {
    XkbStateRec st{};
    XkbGetState(in_, XkbUseCoreKbd, &st);
    int lo, hi;
    XDisplayKeycodes(in_, &lo, &hi);
    for (int level = 0; level < 2; level++) {
      for (int c = lo; c <= hi; c++) {
        if (XkbKeycodeToKeysym(in_, KeyCode(c), st.group, level) == sym && !is_spare(c)) {
          *shift = level == 1;
          return KeyCode(c);
        }
      }
    }
    *shift = false;
    for (const auto& k : spare_) {
      if (k.first == sym) return k.second;
    }
    KeyCode use = 0;
    if (spare_.size() < 8) {
      for (int c = hi; c >= lo && use == 0; c--) {
        if (is_spare(c)) continue;
        int n = 0;
        KeySym* s = XGetKeyboardMapping(in_, KeyCode(c), 1, &n);
        bool free = s != nullptr;
        for (int i = 0; i < n && free; i++) free = s[i] == NoSymbol;
        if (s != nullptr) XFree(s);
        if (free) use = KeyCode(c);
      }
    }
    if (use == 0) {
      if (spare_.empty()) return 0;
      use = spare_.front().second;
      spare_.erase(spare_.begin());
    }
    KeySym both[2] = {sym, sym};
    XChangeKeyboardMapping(in_, use, 2, both, 1);
    XSync(in_, False);
    spare_.push_back({sym, use});
    usleep(15000);  // apps read the changed layout first
    return use;
  }

  bool is_spare(int c) const {
    for (const auto& k : spare_) {
      if (k.second == c) return true;
    }
    return false;
  }

  Display *d_ = nullptr, *in_ = nullptr;
  Window root_ = 0;
  bool fixes_ = false;
  std::mutex m_;
  std::vector<Rect> rects_;
  int at_ = 0, n_ = 0, wx_ = 0, wy_ = 0, buttons_ = 0;
  Rect cur_{0, 0, 0, 0};
  XImage* img_ = nullptr;
  XShmSegmentInfo shm_{};
  std::vector<uint8_t> last_;
  std::map<uint32_t, KeyCode> held_;
  std::vector<std::pair<KeySym, KeyCode>> spare_;
};

}  // namespace

Source* make_source(bool wayland, const char* token) {
  if (!wayland) return new X11();
  // Next to this library. Missing PipeWire only means no sharing on Wayland.
  void* lib = dlopen("libfluidlink_wayland.so", RTLD_NOW);
  if (lib == nullptr) return nullptr;
  auto make = reinterpret_cast<Source* (*)(const char*)>(dlsym(lib, "fls_wayland"));
  return make != nullptr ? make(token) : nullptr;
}
