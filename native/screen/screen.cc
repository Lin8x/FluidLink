#include "screen.h"

#include <stdlib.h>
#include <string.h>
#include <vpx/vp8cx.h>
#include <vpx/vpx_encoder.h>

#include <algorithm>
#include <chrono>
#include <condition_variable>
#include <memory>
#include <mutex>
#include <thread>

using Clock = std::chrono::steady_clock;

// kind 0: a frame (a: 1 when it's a full picture, b: its number). 1: JSON about the screen.
// 2: it ended by itself, data says why (empty: it was stopped where the picture comes from).
typedef void (*Callback)(int32_t kind, uint8_t* data, int32_t len, int32_t a, int32_t b);

namespace {

class Encoder {
 public:
  ~Encoder() { drop(); }

  bool ready(int w, int h) const { return on_ && w == int(cfg_.g_w) && h == int(cfg_.g_h); }

  bool init(int w, int h, int kbps) {
    drop();
    vpx_codec_iface_t* vp9 = vpx_codec_vp9_cx();
    if (vpx_codec_enc_config_default(vp9, &cfg_, 0)) return false;
    cfg_.g_w = w;
    cfg_.g_h = h;
    cfg_.g_timebase = {1, 1000};
    cfg_.g_threads = std::max(1, std::min(4, int(std::thread::hardware_concurrency()) / 2));
    cfg_.g_lag_in_frames = 0;
    cfg_.g_error_resilient = 0;
    cfg_.rc_end_usage = VPX_CBR;
    cfg_.rc_target_bitrate = kbps;
    cfg_.rc_min_quantizer = 4;
    cfg_.rc_max_quantizer = 54;
    cfg_.rc_undershoot_pct = 50;
    cfg_.rc_overshoot_pct = 50;
    cfg_.rc_buf_initial_sz = 400;
    cfg_.rc_buf_optimal_sz = 500;
    cfg_.rc_buf_sz = 800;
    cfg_.rc_dropframe_thresh = 0;
    cfg_.kf_mode = VPX_KF_DISABLED;
    if (vpx_codec_enc_init(&ctx_, vp9, &cfg_, 0)) return false;
    on_ = true;
    vpx_codec_control(&ctx_, VP8E_SET_CPUUSED, 9);
    vpx_codec_control(&ctx_, VP9E_SET_TUNE_CONTENT, VP9E_CONTENT_SCREEN);
    vpx_codec_control(&ctx_, VP9E_SET_AQ_MODE, 3);
    vpx_codec_control(&ctx_, VP9E_SET_ROW_MT, 1);
    vpx_codec_control(&ctx_, VP9E_SET_TILE_COLUMNS, 2);
    vpx_codec_control(&ctx_, VP9E_SET_FRAME_PARALLEL_DECODING, 0);
    vpx_codec_control(&ctx_, VP9E_SET_COLOR_SPACE, VPX_CS_BT_709);
    if (!vpx_img_alloc(&img_, VPX_IMG_FMT_I420, w, h, 32)) return false;
    img_on_ = true;
    img_.cs = VPX_CS_BT_709;
    img_.range = VPX_CR_STUDIO_RANGE;
    pts_ = 0;
    return true;
  }

  void rate(int kbps) {
    if (!on_ || int(cfg_.rc_target_bitrate) == kbps) return;
    cfg_.rc_target_bitrate = kbps;
    vpx_codec_enc_config_set(&ctx_, &cfg_);
  }

  vpx_image_t* image() { return &img_; }

  bool encode(int64_t ms, bool key, std::vector<uint8_t>* out, bool* is_key) {
    out->clear();
    const int64_t pts = std::max(pts_ + 1, ms);
    const auto dur = static_cast<unsigned long>(std::min<int64_t>(200, std::max<int64_t>(1, pts - pts_)));
    pts_ = pts;
    if (vpx_codec_encode(&ctx_, &img_, pts, dur, key ? VPX_EFLAG_FORCE_KF : 0, VPX_DL_REALTIME)) return false;
    vpx_codec_iter_t it = nullptr;
    while (const vpx_codec_cx_pkt_t* p = vpx_codec_get_cx_data(&ctx_, &it)) {
      if (p->kind != VPX_CODEC_CX_FRAME_PKT) continue;
      const auto* b = static_cast<const uint8_t*>(p->data.frame.buf);
      out->insert(out->end(), b, b + p->data.frame.sz);
      *is_key = (p->data.frame.flags & VPX_FRAME_IS_KEY) != 0;
    }
    return true;
  }

 private:
  void drop() {
    if (on_) vpx_codec_destroy(&ctx_);
    if (img_on_) vpx_img_free(&img_);
    on_ = img_on_ = false;
  }
  vpx_codec_ctx_t ctx_{};
  vpx_codec_enc_cfg_t cfg_{};
  vpx_image_t img_{};
  bool on_ = false, img_on_ = false;
  int64_t pts_ = 0;
};

// Smaller pictures: halves while more than twice too big, then blends the four nearest pixels.
class Scaler {
 public:
  Frame fit(Frame f, int w, int h) {
    int i = 0;
    while (f.w >= w * 2 && f.h >= h * 2) f = half(f, &buf_[i ^= 1]);
    if (f.w == w && f.h == h) return f;
    std::vector<uint8_t>& o = buf_[2];
    o.resize(size_t(w) * h * 4);
    const uint32_t sx = uint32_t((uint64_t(f.w - 1) << 16) / std::max(1, w - 1)), sy = uint32_t((uint64_t(f.h - 1) << 16) / std::max(1, h - 1));
    for (int y = 0; y < h; y++) {
      const uint32_t v = uint32_t(y) * sy, vf = (v >> 8) & 255;
      const uint8_t* a = f.data + size_t(v >> 16) * f.stride;
      const uint8_t* b = a + (int(v >> 16) + 1 < f.h ? f.stride : 0);
      uint8_t* d = o.data() + size_t(y) * w * 4;
      for (int x = 0; x < w; x++, d += 4) {
        const uint32_t u = uint32_t(x) * sx, uf = (u >> 8) & 255;
        const size_t p = size_t(u >> 16) * 4, q = p + (int(u >> 16) + 1 < f.w ? 4 : 0);
        for (int c = 0; c < 3; c++) {
          const uint32_t t = a[p + c] * (256 - uf) + a[q + c] * uf, l = b[p + c] * (256 - uf) + b[q + c] * uf;
          d[c] = uint8_t((t * (256 - vf) + l * vf + 32768) >> 16);
        }
      }
    }
    return {o.data(), w * 4, w, h, f.rgb};
  }

 private:
  static Frame half(const Frame& f, std::vector<uint8_t>* o) {
    const int w = f.w / 2, h = f.h / 2;
    o->resize(size_t(w) * h * 4);
    for (int y = 0; y < h; y++) {
      const uint8_t *a = f.data + size_t(y) * 2 * f.stride, *b = a + f.stride;
      uint8_t* d = o->data() + size_t(y) * w * 4;
      for (int x = 0; x < w * 4; x++) {
        const int s = (x & ~3) * 2 + (x & 3);
        d[x] = uint8_t((a[s] + a[s + 4] + b[s] + b[s + 4] + 2) >> 2);
      }
    }
    return {o->data(), w * 4, w, h, f.rgb};
  }
  std::vector<uint8_t> buf_[3];
};

// BT.709, studio range.
void to_i420(const Frame& f, vpx_image_t* im) {
  const int R = f.rgb ? 0 : 2, B = f.rgb ? 2 : 0;
  for (int y = 0; y < f.h; y++) {
    const uint8_t* s = f.data + size_t(y) * f.stride;
    uint8_t* d = im->planes[0] + size_t(y) * im->stride[0];
    for (int x = 0; x < f.w; x++) d[x] = uint8_t((47 * s[x * 4 + R] + 157 * s[x * 4 + 1] + 16 * s[x * 4 + B] + 4224) >> 8);
  }
  for (int y = 0; y < f.h / 2; y++) {
    const uint8_t *a = f.data + size_t(y) * 2 * f.stride, *b = a + f.stride;
    uint8_t *u = im->planes[1] + size_t(y) * im->stride[1], *v = im->planes[2] + size_t(y) * im->stride[2];
    for (int x = 0; x < f.w / 2; x++) {
      const int p = x * 8;
      const int r = a[p + R] + a[p + 4 + R] + b[p + R] + b[p + 4 + R];
      const int g = a[p + 1] + a[p + 5] + b[p + 1] + b[p + 5];
      const int l = a[p + B] + a[p + 4 + B] + b[p + B] + b[p + 4 + B];
      u[x] = uint8_t((-26 * r - 86 * g + 112 * l + 131584) >> 10);
      v[x] = uint8_t((112 * r - 102 * g - 10 * l + 131584) >> 10);
    }
  }
}

struct Session {
  std::unique_ptr<Source> src;
  Callback cb = nullptr;
  std::thread thread;
  std::atomic<bool> run{true}, want_key{true}, live{false};
  std::atomic<int> kbps{8000}, screen{0};
  int max_size = 1920, fps = 30;
  std::mutex m;
  std::condition_variable cv;
  int seq = 0, acked = 0;  // under m

  void say(int kind, const std::string& s, int a = 0, int b = 0) {
    auto* p = static_cast<uint8_t*>(malloc(s.size() + 1));
    memcpy(p, s.c_str(), s.size() + 1);
    cb(kind, p, int32_t(s.size()), a, b);
  }

  // Frames that are on their way, at most. More only add delay on a slow connection.
  static constexpr int kWindow = 5;

  void loop() {
    if (!src->open(run)) {
      src->close();
      if (run) say(2, src->error.empty() ? "The screen can’t be captured" : src->error);
      return;
    }
    live = true;
    Encoder enc;
    Scaler scale;
    std::vector<uint8_t> out;
    int screens = 0, at = -1, w = 0, h = 0, settle = 0;
    const auto t0 = Clock::now();
    auto next = t0, last = t0;
    while (run) {
      {
        std::unique_lock<std::mutex> l(m);
        cv.wait_until(l, next, [&] { return !run.load(); });
        if (!run) break;
        if (seq - acked >= kWindow) {
          cv.wait_for(l, std::chrono::milliseconds(50));
          continue;
        }
      }
      next = std::max(next + std::chrono::microseconds(1000000 / fps), Clock::now());
      const int want = std::max(0, std::min(screen.load(), src->screens() - 1));
      if (want != at) src->select(want);
      Frame f;
      const bool changed = src->grab(&f);
      if (!src->error.empty()) {
        run = false;
        src->close();
        live = false;
        say(2, src->error == "-" ? "" : src->error);
        return;
      }
      if (f.data == nullptr) continue;
      const int big = std::max(f.w, f.h);
      const double k = big > max_size ? double(max_size) / big : 1;
      const int ow = std::max(16, int(f.w * k + .5)) & ~1, oh = std::max(16, int(f.h * k + .5)) & ~1;
      if (ow != w || oh != h || want != at || src->screens() != screens) {
        w = ow;
        h = oh;
        at = want;
        screens = src->screens();
        say(1, "{\"w\":" + std::to_string(w) + ",\"h\":" + std::to_string(h) + ",\"screen\":" + std::to_string(at) + ",\"screens\":" + std::to_string(screens) + ",\"token\":\"" + src->token + "\"}");
      }
      bool key = want_key.exchange(false);
      if (!enc.ready(w, h)) {
        if (!enc.init(w, h, kbps)) {
          run = false;
          src->close();
          live = false;
          say(2, "The screen can’t be sent");
          return;
        }
        key = true;
      }
      // After the last change a few more passes make text sharp, then nothing is sent at all.
      if (changed || key) {
        settle = 10;
      } else if (settle == 0 || Clock::now() - last < std::chrono::milliseconds(80)) {
        continue;
      } else {
        settle--;
      }
      if (changed || key) {
        Frame s = (f.w == w || f.w == w + 1) && (f.h == h || f.h == h + 1) ? f : scale.fit(f, w, h);
        s.w = w;
        s.h = h;
        to_i420(s, enc.image());
      }
      enc.rate(kbps);
      last = Clock::now();
      bool full = false;
      if (!enc.encode(std::chrono::duration_cast<std::chrono::milliseconds>(last - t0).count(), key, &out, &full)) {
        want_key = true;
        continue;
      }
      if (out.empty()) continue;
      int n;
      {
        std::lock_guard<std::mutex> l(m);
        n = ++seq;
      }
      auto* p = static_cast<uint8_t*>(malloc(out.size()));
      memcpy(p, out.data(), out.size());
      cb(0, p, int32_t(out.size()), full, n);
    }
    live = false;
    src->close();
  }
};

std::unique_ptr<Session> now;

Source* input() { return now && now->live ? now->src.get() : nullptr; }

}  // namespace

// All of these are called from one thread, the app's main one.

FLS_API int32_t fls_version() { return 1; }

FLS_API void fls_stop() {
  if (!now) return;
  now->run = false;
  now->cv.notify_all();
  if (now->thread.joinable()) now->thread.join();
  now.reset();
}

FLS_API void fls_start(int32_t wayland, int32_t max_size, int32_t kbps, int32_t fps, const char* token, Callback cb) {
  fls_stop();
  now = std::make_unique<Session>();
  now->max_size = max_size;
  now->kbps = kbps;
  now->fps = fps;
  now->cb = cb;
  now->src.reset(make_source(wayland != 0, token));
  if (!now->src) {
    now->say(2, "This computer can’t share its screen");
    now.reset();
    return;
  }
  Session* s = now.get();
  s->thread = std::thread([s] { s->loop(); });
}

FLS_API uint8_t* fls_alloc(int32_t n) { return static_cast<uint8_t*>(malloc(size_t(n))); }
FLS_API void fls_free(uint8_t* p) { free(p); }

FLS_API void fls_ack(int32_t seq) {
  if (!now) return;
  {
    std::lock_guard<std::mutex> l(now->m);
    if (seq > now->acked && seq <= now->seq) now->acked = seq;
  }
  now->cv.notify_all();
}

// The other side connects (again): start with a full picture, and forget what was on its way.
FLS_API void fls_restart() {
  if (!now) return;
  now->want_key = true;
  {
    std::lock_guard<std::mutex> l(now->m);
    now->acked = now->seq;
  }
  now->cv.notify_all();
}

FLS_API void fls_rate(int32_t kbps) {
  if (now) now->kbps = kbps;
}
FLS_API void fls_screen(int32_t i) {
  if (now) now->screen = i;
}
FLS_API void fls_move(int32_t x, int32_t y) {
  if (Source* s = input()) s->move(x, y);
}
FLS_API void fls_button(int32_t b, int32_t down) {
  if (Source* s = input()) s->button(b, down != 0);
}
FLS_API void fls_wheel(int32_t dx, int32_t dy) {
  if (Source* s = input()) s->wheel(dx, dy);
}
FLS_API void fls_key(uint32_t keysym, int32_t down) {
  if (Source* s = input()) s->key(keysym, down != 0);
}
FLS_API void fls_text(uint32_t codepoint) {
  if (Source* s = input()) s->text(codepoint);
}
