// Wayland: the desktop's own question (the RemoteDesktop portal), which can remember the answer,
// then PipeWire for the picture and the portal for input. Works the same on KDE and GNOME.
#include <gio/gio.h>
#include <gio/gunixfdlist.h>
#include <pipewire/pipewire.h>
#include <spa/param/video/format-utils.h>
#include <spa/pod/builder.h>
#include <string.h>

#include <algorithm>
#include <map>
#include <mutex>

#include "screen.h"

namespace {

constexpr char kBus[] = "org.freedesktop.portal.Desktop";
constexpr char kPath[] = "/org/freedesktop/portal/desktop";
constexpr char kRemote[] = "org.freedesktop.portal.RemoteDesktop";
constexpr char kCast[] = "org.freedesktop.portal.ScreenCast";

struct Screen {
  uint32_t node = 0;
  int w = 0, h = 0;  // as the desktop counts, for the pointer
};

class Wayland : public Source {
 public:
  explicit Wayland(const char* t) { token = t != nullptr ? t : ""; }
  ~Wayland() override {
    if (bus_ != nullptr) {
      for (int b = 1; b <= 3; b++) {
        if (buttons_ & (1 << b)) button(b, false);
      }
      for (const auto& k : held_) sym(k.first, false);
      if (!session_.empty()) {
        g_dbus_connection_call(bus_, kBus, session_.c_str(), "org.freedesktop.portal.Session", "Close", nullptr, nullptr, G_DBUS_CALL_FLAGS_NONE, -1, nullptr, nullptr, nullptr);
      }
      g_dbus_connection_flush(bus_, nullptr, nullptr, nullptr);
      g_object_unref(bus_);
    }
  }

  bool open(const std::atomic<bool>& run) override {
    main_ = g_main_context_new();
    g_main_context_push_thread_default(main_);
    const bool ok = ask(run) && play();
    if (!ok && error.empty()) error = "The desktop didn’t allow sharing the screen";
    return ok;
  }

  void close() override {
    if (loop_ != nullptr) pw_thread_loop_stop(loop_);
    unplay();
    if (core_ != nullptr) pw_core_disconnect(core_);
    if (ctx_ != nullptr) pw_context_destroy(ctx_);
    if (loop_ != nullptr) pw_thread_loop_destroy(loop_);
    core_ = nullptr;
    ctx_ = nullptr;
    loop_ = nullptr;
    if (closed_ != 0) g_dbus_connection_signal_unsubscribe(bus_, closed_);
    closed_ = 0;
    if (main_ != nullptr) {
      while (g_main_context_iteration(main_, FALSE)) {
      }
      g_main_context_pop_thread_default(main_);
      g_main_context_unref(main_);
      main_ = nullptr;
    }
  }

  int screens() override { return std::max(1, int(list_.size())); }

  void select(int i) override {
    if (i == at_ || size_t(i) >= list_.size()) return;
    pw_thread_loop_lock(loop_);
    unplay();
    at_ = i;
    connect();
    pw_thread_loop_unlock(loop_);
  }

  bool grab(Frame* f) override {
    while (g_main_context_iteration(main_, FALSE)) {
    }
    if (gone_) {
      error = "-";
      return false;
    }
    std::lock_guard<std::mutex> l(m_);
    if (w_ == 0) return false;
    const bool changed = fresh_;
    if (fresh_) shown_.swap(got_);
    fresh_ = false;
    sw_ = changed ? w_ : sw_;
    sh_ = changed ? h_ : sh_;
    if (shown_.size() < size_t(sw_) * sh_ * 4 || sw_ == 0) return false;
    f->data = shown_.data();
    f->stride = sw_ * 4;
    f->w = sw_;
    f->h = sh_;
    f->rgb = rgb_;
    return changed;
  }

  void move(int x, int y) override {
    const size_t i = size_t(at_.load());
    if (i >= list_.size()) return;
    Screen s = list_[i];
    if (s.w < 2 || s.h < 2) {
      std::lock_guard<std::mutex> l(m_);
      s.w = w_;
      s.h = h_;
    }
    send("NotifyPointerMotionAbsolute", g_variant_new("(oa{sv}udd)", session_.c_str(), nullptr, s.node, double(x) * (s.w - 1) / 65535, double(y) * (s.h - 1) / 65535));
  }

  void button(int b, bool down) override {
    if (b < 1 || b > 3) return;
    const int code = b == 1 ? 0x110 : b == 2 ? 0x112 : 0x111;
    buttons_ = down ? buttons_ | (1 << b) : buttons_ & ~(1 << b);
    send("NotifyPointerButton", g_variant_new("(oa{sv}iu)", session_.c_str(), nullptr, code, down ? 1u : 0u));
  }

  void wheel(int dx, int dy) override {
    // The portal's down and right are positive.
    notch(&wy_, -dy, 0);
    notch(&wx_, -dx, 1);
  }

  void key(uint32_t k, bool down) override {
    if (down) {
      held_[k] = true;
    } else if (held_.erase(k) == 0) {
      return;
    }
    sym(k, down);
  }

  void text(uint32_t cp) override {
    const uint32_t k = cp == '\n' ? 0xff0d : cp == '\t' ? 0xff09 : cp < 0x100 ? cp : 0x01000000 | cp;
    sym(k, true);
    sym(k, false);
  }

 private:
  void sym(uint32_t k, bool down) { send("NotifyKeyboardKeysym", g_variant_new("(oa{sv}iu)", session_.c_str(), nullptr, int(k), down ? 1u : 0u)); }

  void notch(int* sum, int d, uint32_t axis) {
    *sum += d;
    const int n = *sum / 120;
    *sum -= n * 120;
    if (n != 0) send("NotifyPointerAxisDiscrete", g_variant_new("(oa{sv}ui)", session_.c_str(), nullptr, axis, n));
  }

  void send(const char* method, GVariant* args) { g_dbus_connection_call(bus_, kBus, kPath, kRemote, method, args, nullptr, G_DBUS_CALL_FLAGS_NONE, -1, nullptr, nullptr, nullptr); }

  struct Answer {
    bool done = false;
    uint32_t code = 2;
    GVariant* results = nullptr;
  };

  static void on_answer(GDBusConnection*, const char*, const char*, const char*, const char*, GVariant* v, gpointer p) {
    auto* a = static_cast<Answer*>(p);
    if (a->done) return;
    a->done = true;
    g_variant_get(v, "(u@a{sv})", &a->code, &a->results);
  }

  static void on_closed(GDBusConnection*, const char*, const char*, const char*, const char*, GVariant*, gpointer p) { static_cast<Wayland*>(p)->gone_ = true; }

  // One portal request: calls it and waits for its answer, which may take the person a while.
  // [args] is everything up to the options; [opts] gets the request's own name added.
  GVariant* request(const char* iface, const char* method, std::vector<GVariant*> args, GVariantBuilder* opts, const std::atomic<bool>& run) {
    std::string me = g_dbus_connection_get_unique_name(bus_) + 1;
    std::replace(me.begin(), me.end(), '.', '_');
    const std::string name = "fluidlink" + std::to_string(++count_) + "_" + std::to_string(g_random_int());
    const std::string path = std::string(kPath) + "/request/" + me + "/" + name;
    g_variant_builder_add(opts, "{sv}", "handle_token", g_variant_new_string(name.c_str()));
    args.push_back(g_variant_builder_end(opts));
    Answer a;
    const guint sub = g_dbus_connection_signal_subscribe(bus_, kBus, "org.freedesktop.portal.Request", "Response", path.c_str(), nullptr, G_DBUS_SIGNAL_FLAGS_NONE,
                                                         on_answer, &a, nullptr);
    GError* e = nullptr;
    GVariant* r = g_dbus_connection_call_sync(bus_, kBus, kPath, iface, method, g_variant_new_tuple(args.data(), args.size()), nullptr, G_DBUS_CALL_FLAGS_NONE, 30000, nullptr, &e);
    if (r == nullptr) {
      g_warning("FluidLink: %s: %s", method, e->message);
      error = g_dbus_error_is_remote_error(e) ? "This desktop has no way to share the screen" : "The desktop didn’t answer";
      g_error_free(e);
    } else {
      g_variant_unref(r);
      while (!a.done && run) {
        if (!g_main_context_iteration(main_, FALSE)) g_usleep(20000);
      }
      if (!a.done) {
        g_dbus_connection_call(bus_, kBus, path.c_str(), "org.freedesktop.portal.Request", "Close", nullptr, nullptr, G_DBUS_CALL_FLAGS_NONE, -1, nullptr, nullptr, nullptr);
      }
    }
    g_dbus_connection_signal_unsubscribe(bus_, sub);
    while (g_main_context_iteration(main_, FALSE)) {
    }
    if (a.done && a.code == 0) return a.results;
    if (a.results != nullptr) g_variant_unref(a.results);
    return nullptr;
  }

  bool ask(const std::atomic<bool>& run) {
    bus_ = g_bus_get_sync(G_BUS_TYPE_SESSION, nullptr, nullptr);
    if (bus_ == nullptr) return false;
    GVariantBuilder o;
    g_variant_builder_init(&o, G_VARIANT_TYPE_VARDICT);
    g_variant_builder_add(&o, "{sv}", "session_handle_token", g_variant_new_string(("fluidlink" + std::to_string(g_random_int())).c_str()));
    GVariant* r = request(kRemote, "CreateSession", {}, &o, run);
    if (r == nullptr) return false;
    const char* h = nullptr;
    // A string by the letter of the portal, an object path on some desktops.
    GVariant* hv = g_variant_lookup_value(r, "session_handle", nullptr);
    if (hv != nullptr && (g_variant_is_of_type(hv, G_VARIANT_TYPE_STRING) || g_variant_is_of_type(hv, G_VARIANT_TYPE_OBJECT_PATH))) h = g_variant_get_string(hv, nullptr);
    if (h != nullptr) session_ = h;
    if (hv != nullptr) g_variant_unref(hv);
    g_variant_unref(r);
    if (session_.empty()) return false;
    closed_ = g_dbus_connection_signal_subscribe(bus_, kBus, "org.freedesktop.portal.Session", "Closed", session_.c_str(), nullptr, G_DBUS_SIGNAL_FLAGS_NONE, on_closed, this, nullptr);

    g_variant_builder_init(&o, G_VARIANT_TYPE_VARDICT);
    g_variant_builder_add(&o, "{sv}", "types", g_variant_new_uint32(3));
    g_variant_builder_add(&o, "{sv}", "persist_mode", g_variant_new_uint32(2));
    if (!token.empty()) g_variant_builder_add(&o, "{sv}", "restore_token", g_variant_new_string(token.c_str()));
    r = request(kRemote, "SelectDevices", {g_variant_new_object_path(session_.c_str())}, &o, run);
    if (r == nullptr) return false;
    g_variant_unref(r);

    g_variant_builder_init(&o, G_VARIANT_TYPE_VARDICT);
    g_variant_builder_add(&o, "{sv}", "types", g_variant_new_uint32(1));
    g_variant_builder_add(&o, "{sv}", "multiple", g_variant_new_boolean(TRUE));
    g_variant_builder_add(&o, "{sv}", "cursor_mode", g_variant_new_uint32(2));
    r = request(kCast, "SelectSources", {g_variant_new_object_path(session_.c_str())}, &o, run);
    if (r == nullptr) return false;
    g_variant_unref(r);

    g_variant_builder_init(&o, G_VARIANT_TYPE_VARDICT);
    r = request(kRemote, "Start", {g_variant_new_object_path(session_.c_str()), g_variant_new_string("")}, &o, run);
    if (r == nullptr) return false;
    token.clear();  // each one works once
    const char* t = nullptr;
    if (g_variant_lookup(r, "restore_token", "&s", &t)) {
      // It goes into JSON, so only what tokens are made of.
      for (const char* c = t; *c != 0; c++) {
        if (g_ascii_isalnum(*c) || strchr("-_.:{}+/=", *c) != nullptr) token += *c;
      }
      if (token != t) token.clear();
    }
    GVariantIter* it = nullptr;
    if (g_variant_lookup(r, "streams", "a(ua{sv})", &it)) {
      uint32_t node;
      GVariant* p;
      while (g_variant_iter_next(it, "(u@a{sv})", &node, &p)) {
        Screen s;
        s.node = node;
        g_variant_lookup(p, "size", "(ii)", &s.w, &s.h);
        g_variant_unref(p);
        list_.push_back(s);
      }
      g_variant_iter_free(it);
    }
    g_variant_unref(r);
    return !list_.empty();
  }

  bool play() {
    GError* e = nullptr;
    GUnixFDList* fds = nullptr;
    GVariant* r = g_dbus_connection_call_with_unix_fd_list_sync(bus_, kBus, kPath, kCast, "OpenPipeWireRemote", g_variant_new("(oa{sv})", session_.c_str(), nullptr), G_VARIANT_TYPE("(h)"), G_DBUS_CALL_FLAGS_NONE, 10000, nullptr, &fds, nullptr, &e);
    if (r == nullptr) {
      g_warning("FluidLink: OpenPipeWireRemote: %s", e->message);
      g_error_free(e);
      return false;
    }
    int i = 0;
    g_variant_get(r, "(h)", &i);
    const int fd = g_unix_fd_list_get(fds, i, nullptr);
    g_variant_unref(r);
    g_object_unref(fds);
    if (fd < 0) return false;
    pw_init(nullptr, nullptr);
    loop_ = pw_thread_loop_new("fluidlink-screen", nullptr);
    ctx_ = pw_context_new(pw_thread_loop_get_loop(loop_), nullptr, 0);
    if (ctx_ == nullptr || pw_thread_loop_start(loop_) < 0) return false;
    pw_thread_loop_lock(loop_);
    core_ = pw_context_connect_fd(ctx_, fd, nullptr, 0);
    const bool ok = core_ != nullptr && connect();
    pw_thread_loop_unlock(loop_);
    return ok;
  }

  bool connect() {
    stream_ = pw_stream_new(core_, "FluidLink screen", pw_properties_new(PW_KEY_MEDIA_TYPE, "Video", PW_KEY_MEDIA_CATEGORY, "Capture", PW_KEY_MEDIA_ROLE, "Screen", nullptr));
    if (stream_ == nullptr) return false;
    static const pw_stream_events events = [] {
      pw_stream_events e{};
      e.version = PW_VERSION_STREAM_EVENTS;
      e.param_changed = on_param;
      e.process = on_process;
      return e;
    }();
    hook_ = {};
    pw_stream_add_listener(stream_, &hook_, &events, this);
    uint8_t buf[1024];
    spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof(buf));
    const spa_rectangle def = SPA_RECTANGLE(1920, 1080), lo = SPA_RECTANGLE(1, 1), hi = SPA_RECTANGLE(16384, 16384);
    const spa_fraction fd = SPA_FRACTION(30, 1), fl = SPA_FRACTION(0, 1), fh = SPA_FRACTION(240, 1);
    const spa_pod* params[1];
    params[0] = static_cast<const spa_pod*>(spa_pod_builder_add_object(
        &b, SPA_TYPE_OBJECT_Format, SPA_PARAM_EnumFormat, SPA_FORMAT_mediaType, SPA_POD_Id(SPA_MEDIA_TYPE_video), SPA_FORMAT_mediaSubtype, SPA_POD_Id(SPA_MEDIA_SUBTYPE_raw), SPA_FORMAT_VIDEO_format,
        SPA_POD_CHOICE_ENUM_Id(5, SPA_VIDEO_FORMAT_BGRx, SPA_VIDEO_FORMAT_BGRx, SPA_VIDEO_FORMAT_BGRA, SPA_VIDEO_FORMAT_RGBx, SPA_VIDEO_FORMAT_RGBA), SPA_FORMAT_VIDEO_size, SPA_POD_CHOICE_RANGE_Rectangle(&def, &lo, &hi),
        SPA_FORMAT_VIDEO_framerate, SPA_POD_CHOICE_RANGE_Fraction(&fd, &fl, &fh)));
    return pw_stream_connect(stream_, PW_DIRECTION_INPUT, list_[at_].node, pw_stream_flags(PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS), params, 1) >= 0;
  }

  void unplay() {
    if (stream_ == nullptr) return;
    spa_hook_remove(&hook_);
    pw_stream_destroy(stream_);
    stream_ = nullptr;
  }

  static void on_param(void* p, uint32_t id, const spa_pod* pod) {
    auto* s = static_cast<Wayland*>(p);
    if (pod == nullptr || id != SPA_PARAM_Format) return;
    spa_video_info_raw info{};
    if (spa_format_video_raw_parse(pod, &info) < 0) return;
    s->vw_ = int(info.size.width);
    s->vh_ = int(info.size.height);
    s->vrgb_ = info.format == SPA_VIDEO_FORMAT_RGBx || info.format == SPA_VIDEO_FORMAT_RGBA;
    uint8_t buf[512];
    spa_pod_builder b = SPA_POD_BUILDER_INIT(buf, sizeof(buf));
    // Ordinary memory, not graphics card buffers.
    const spa_pod* params[1];
    params[0] = static_cast<const spa_pod*>(spa_pod_builder_add_object(&b, SPA_TYPE_OBJECT_ParamBuffers, SPA_PARAM_Buffers, SPA_PARAM_BUFFERS_buffers, SPA_POD_CHOICE_RANGE_Int(4, 2, 8), SPA_PARAM_BUFFERS_dataType,
                                                                       SPA_POD_CHOICE_FLAGS_Int((1 << SPA_DATA_MemPtr) | (1 << SPA_DATA_MemFd))));
    pw_stream_update_params(s->stream_, params, 1);
  }

  static void on_process(void* p) {
    auto* s = static_cast<Wayland*>(p);
    pw_buffer* last = nullptr;
    while (pw_buffer* b = pw_stream_dequeue_buffer(s->stream_)) {
      if (last != nullptr) pw_stream_queue_buffer(s->stream_, last);
      last = b;
    }
    if (last == nullptr) return;
    const spa_data& d = last->buffer->datas[0];
    const int w = s->vw_, h = s->vh_;
    if (d.data != nullptr && d.chunk != nullptr && d.chunk->size > 0 && (d.chunk->flags & SPA_CHUNK_FLAG_CORRUPTED) == 0 && w > 0) {
      const int stride = d.chunk->stride > 0 ? d.chunk->stride : w * 4;
      const size_t off = d.chunk->offset;
      if (stride >= w * 4 && off + size_t(stride) * (h - 1) + size_t(w) * 4 <= d.maxsize) {
        std::lock_guard<std::mutex> l(s->m_);
        s->got_.resize(size_t(w) * h * 4);
        for (int y = 0; y < h; y++) memcpy(s->got_.data() + size_t(y) * w * 4, static_cast<const uint8_t*>(d.data) + off + size_t(y) * stride, size_t(w) * 4);
        s->w_ = w;
        s->h_ = h;
        s->rgb_ = s->vrgb_;
        s->fresh_ = true;
      }
    }
    pw_stream_queue_buffer(s->stream_, last);
  }

  GMainContext* main_ = nullptr;
  GDBusConnection* bus_ = nullptr;
  guint closed_ = 0;
  int count_ = 0;
  bool gone_ = false;
  std::string session_;
  std::vector<Screen> list_;
  std::atomic<int> at_{0};

  pw_thread_loop* loop_ = nullptr;
  pw_context* ctx_ = nullptr;
  pw_core* core_ = nullptr;
  pw_stream* stream_ = nullptr;
  spa_hook hook_{};
  int vw_ = 0, vh_ = 0;  // PipeWire's thread only
  bool vrgb_ = false;

  std::mutex m_;
  std::vector<uint8_t> got_, shown_;
  int w_ = 0, h_ = 0, sw_ = 0, sh_ = 0;
  bool rgb_ = false, fresh_ = false;

  int buttons_ = 0, wx_ = 0, wy_ = 0;
  std::map<uint32_t, bool> held_;
};

}  // namespace

FLS_API Source* fls_wayland(const char* token) { return new Wayland(token); }
