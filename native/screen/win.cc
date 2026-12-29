// Windows: desktop duplication for the picture (GDI where that isn't there), SendInput for input.
// The lock screen and administrator questions are Windows' own desktop, which no app sees.
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
// After windows.h.
#include <d3d11.h>
#include <dxgi1_2.h>
#include <wrl/client.h>
#include <wtsapi32.h>

#include <algorithm>
#include <map>
#include <mutex>

#include "screen.h"

using Microsoft::WRL::ComPtr;

namespace {

struct Mon {
  RECT r;
  bool primary;
  bool operator==(const Mon& o) const { return EqualRect(&r, &o.r) != 0; }
};

BOOL CALLBACK add_mon(HMONITOR h, HDC, LPRECT, LPARAM p) {
  MONITORINFO mi{};
  mi.cbSize = sizeof(mi);
  if (GetMonitorInfoW(h, &mi)) reinterpret_cast<std::vector<Mon>*>(p)->push_back({mi.rcMonitor, (mi.dwFlags & MONITORINFOF_PRIMARY) != 0});
  return TRUE;
}

WORD vk_of(uint32_t s) {
  static const std::map<uint32_t, WORD> m = {
      {0xff08, VK_BACK},   {0xff09, VK_TAB},   {0xff0d, VK_RETURN}, {0xff1b, VK_ESCAPE}, {0xffff, VK_DELETE}, {0xff50, VK_HOME},  {0xff51, VK_LEFT},     {0xff52, VK_UP},
      {0xff53, VK_RIGHT},  {0xff54, VK_DOWN},  {0xff55, VK_PRIOR},  {0xff56, VK_NEXT},   {0xff57, VK_END},    {0xff63, VK_INSERT}, {0xffe1, VK_LSHIFT},   {0xffe3, VK_LCONTROL},
      {0xffe9, VK_LMENU},  {0xffeb, VK_LWIN},  {0xff61, VK_SNAPSHOT}, {0xff67, VK_APPS},
  };
  const auto it = m.find(s);
  if (it != m.end()) return it->second;
  if (s >= 0xffbe && s <= 0xffc9) return WORD(VK_F1 + (s - 0xffbe));
  if (s >= 0x20 && s < 0x100) {
    const SHORT k = VkKeyScanW(WCHAR(s));
    if (k != -1) return WORD(k & 0xff);
  }
  return 0;
}

bool extended(WORD vk) {
  return vk == VK_HOME || vk == VK_END || vk == VK_LEFT || vk == VK_RIGHT || vk == VK_UP || vk == VK_DOWN || vk == VK_PRIOR || vk == VK_NEXT || vk == VK_INSERT || vk == VK_DELETE || vk == VK_LWIN || vk == VK_APPS || vk == VK_SNAPSHOT;
}

class Win : public Source {
 public:
  ~Win() override {
    for (int b = 1; b <= 3; b++) {
      if (buttons_ & (1 << b)) button(b, false);
    }
    for (const auto& k : held_) send_key(k.second, false);
  }

  bool open(const std::atomic<bool>&) override {
    find();
    return true;
  }

  void close() override {
    drop();
    if (dc_ != nullptr) DeleteDC(dc_);
    if (bmp_ != nullptr) DeleteObject(bmp_);
    dc_ = nullptr;
    bmp_ = nullptr;
  }

  int screens() override { return int(mons_.size()); }
  void select(int i) override {
    std::lock_guard<std::mutex> l(m_);
    at_ = i;
  }

  bool grab(Frame* f) override {
    if (++n_ % 45 == 0) find();
    const RECT r = rect();
    const int w = r.right - r.left, h = r.bottom - r.top;
    if (w < 16 || h < 16) return false;
    if (!EqualRect(&r, &cur_)) {
      cur_ = r;
      if (!canvas(w, h)) return false;
      drop();
      duplicate();
      fresh_ = true;
    }
    // Attached to the desktop with the input, or nothing can be read (locked, or a question
    // from Windows).
    if (HDESK desk = OpenInputDesktop(0, FALSE, GENERIC_READ)) {
      CloseDesktop(desk);
    } else {
      return false;
    }
    bool changed = dup_ ? from_dup(w, h) : from_gdi(w, h);
    CURSORINFO ci{};
    ci.cbSize = sizeof(ci);
    const bool ptr = GetCursorInfo(&ci) && (ci.flags & CURSOR_SHOWING) != 0;
    if (ptr != had_ || (ptr && (ci.ptScreenPos.x != pos_.x || ci.ptScreenPos.y != pos_.y || ci.hCursor != cursor_))) changed = true;
    if (!changed && !fresh_) {
      give(f, w, h);
      return false;
    }
    had_ = ptr;
    pos_ = ci.ptScreenPos;
    cursor_ = ci.hCursor;
    memcpy(bits_, clean_.data(), clean_.size());
    ICONINFO ii{};
    if (ptr && GetIconInfo(ci.hCursor, &ii)) {
      DrawIconEx(dc_, ci.ptScreenPos.x - r.left - int(ii.xHotspot), ci.ptScreenPos.y - r.top - int(ii.yHotspot), ci.hCursor, 0, 0, 0, nullptr, DI_NORMAL);
      if (ii.hbmColor != nullptr) DeleteObject(ii.hbmColor);
      if (ii.hbmMask != nullptr) DeleteObject(ii.hbmMask);
      GdiFlush();
    }
    fresh_ = false;
    give(f, w, h);
    return true;
  }

  void move(int x, int y) override {
    const RECT r = rect();
    const int vx = GetSystemMetrics(SM_XVIRTUALSCREEN), vy = GetSystemMetrics(SM_YVIRTUALSCREEN);
    const int vw = std::max(2, GetSystemMetrics(SM_CXVIRTUALSCREEN)), vh = std::max(2, GetSystemMetrics(SM_CYVIRTUALSCREEN));
    const int64_t px = r.left + int64_t(x) * (r.right - r.left - 1) / 65535 - vx, py = r.top + int64_t(y) * (r.bottom - r.top - 1) / 65535 - vy;
    INPUT i{};
    i.type = INPUT_MOUSE;
    i.mi.dx = LONG((px * 65535 + vw / 2) / (vw - 1));
    i.mi.dy = LONG((py * 65535 + vh / 2) / (vh - 1));
    i.mi.dwFlags = MOUSEEVENTF_MOVE | MOUSEEVENTF_ABSOLUTE | MOUSEEVENTF_VIRTUALDESK;
    SendInput(1, &i, sizeof(i));
  }

  void button(int b, bool down) override {
    if (b < 1 || b > 3) return;
    if (GetSystemMetrics(SM_SWAPBUTTON) && b != 2) b = 4 - b;
    INPUT i{};
    i.type = INPUT_MOUSE;
    i.mi.dwFlags = b == 1 ? (down ? MOUSEEVENTF_LEFTDOWN : MOUSEEVENTF_LEFTUP) : b == 2 ? (down ? MOUSEEVENTF_MIDDLEDOWN : MOUSEEVENTF_MIDDLEUP) : (down ? MOUSEEVENTF_RIGHTDOWN : MOUSEEVENTF_RIGHTUP);
    SendInput(1, &i, sizeof(i));
    if (GetSystemMetrics(SM_SWAPBUTTON) && b != 2) b = 4 - b;
    buttons_ = down ? buttons_ | (1 << b) : buttons_ & ~(1 << b);
  }

  void wheel(int dx, int dy) override {
    INPUT i[2]{};
    int n = 0;
    if (dy != 0) {
      i[n].type = INPUT_MOUSE;
      i[n].mi.mouseData = DWORD(dy);
      i[n++].mi.dwFlags = MOUSEEVENTF_WHEEL;
    }
    if (dx != 0) {
      i[n].type = INPUT_MOUSE;
      i[n].mi.mouseData = DWORD(-dx);
      i[n++].mi.dwFlags = MOUSEEVENTF_HWHEEL;
    }
    if (n > 0) SendInput(UINT(n), i, sizeof(INPUT));
  }

  void key(uint32_t sym, bool down) override {
    if (down) {
      const WORD vk = vk_of(sym);
      if (vk == 0) return;
      held_[sym] = vk;
      send_key(vk, true);
    } else {
      const auto it = held_.find(sym);
      if (it == held_.end()) return;
      send_key(it->second, false);
      held_.erase(it);
    }
  }

  void text(uint32_t cp) override {
    if (cp == '\n' || cp == '\t') {
      const WORD vk = cp == '\n' ? VK_RETURN : VK_TAB;
      send_key(vk, true);
      send_key(vk, false);
      return;
    }
    WCHAR u[2];
    int n = 1;
    if (cp >= 0x10000) {
      u[0] = WCHAR(0xd800 + ((cp - 0x10000) >> 10));
      u[1] = WCHAR(0xdc00 + ((cp - 0x10000) & 0x3ff));
      n = 2;
    } else {
      u[0] = WCHAR(cp);
    }
    INPUT i[4]{};
    for (int k = 0; k < n * 2; k++) {
      i[k].type = INPUT_KEYBOARD;
      i[k].ki.wScan = u[k % n];
      i[k].ki.dwFlags = KEYEVENTF_UNICODE | (k >= n ? KEYEVENTF_KEYUP : 0);
    }
    SendInput(UINT(n * 2), i, sizeof(INPUT));
  }

 private:
  static void send_key(WORD vk, bool down) {
    INPUT i{};
    i.type = INPUT_KEYBOARD;
    i.ki.wVk = vk;
    i.ki.wScan = WORD(MapVirtualKeyW(vk, MAPVK_VK_TO_VSC));
    i.ki.dwFlags = (down ? 0 : KEYEVENTF_KEYUP) | (extended(vk) ? KEYEVENTF_EXTENDEDKEY : 0);
    SendInput(1, &i, sizeof(i));
  }

  void find() {
    std::vector<Mon> v;
    EnumDisplayMonitors(nullptr, nullptr, add_mon, reinterpret_cast<LPARAM>(&v));
    std::stable_sort(v.begin(), v.end(), [](const Mon& a, const Mon& b) { return a.primary && !b.primary; });
    std::lock_guard<std::mutex> l(m_);
    if (!v.empty()) mons_ = v;
  }

  RECT rect() {
    std::lock_guard<std::mutex> l(m_);
    if (mons_.empty()) return {0, 0, 0, 0};
    return mons_[size_t(at_) < mons_.size() ? at_ : 0].r;
  }

  bool canvas(int w, int h) {
    if (dc_ == nullptr) dc_ = CreateCompatibleDC(nullptr);
    BITMAPINFO bi{};
    bi.bmiHeader.biSize = sizeof(bi.bmiHeader);
    bi.bmiHeader.biWidth = w;
    bi.bmiHeader.biHeight = -h;
    bi.bmiHeader.biPlanes = 1;
    bi.bmiHeader.biBitCount = 32;
    void* bits = nullptr;
    HBITMAP b = CreateDIBSection(dc_, &bi, DIB_RGB_COLORS, &bits, nullptr, 0);
    if (b == nullptr) return false;
    SelectObject(dc_, b);
    if (bmp_ != nullptr) DeleteObject(bmp_);
    bmp_ = b;
    bits_ = static_cast<uint8_t*>(bits);
    clean_.assign(size_t(w) * h * 4, 0);
    return true;
  }

  void duplicate() {
    ComPtr<IDXGIFactory1> fac;
    if (FAILED(CreateDXGIFactory1(IID_PPV_ARGS(&fac)))) return;
    ComPtr<IDXGIAdapter1> ad;
    for (UINT a = 0; SUCCEEDED(fac->EnumAdapters1(a, ad.ReleaseAndGetAddressOf())); a++) {
      ComPtr<IDXGIOutput> out;
      for (UINT o = 0; SUCCEEDED(ad->EnumOutputs(o, out.ReleaseAndGetAddressOf())); o++) {
        DXGI_OUTPUT_DESC d{};
        // A turned screen comes unturned from here: leave that to GDI.
        if (FAILED(out->GetDesc(&d)) || !EqualRect(&d.DesktopCoordinates, &cur_) || d.Rotation > DXGI_MODE_ROTATION_IDENTITY) continue;
        ComPtr<IDXGIOutput1> out1;
        if (FAILED(out.As(&out1))) return;
        if (FAILED(D3D11CreateDevice(ad.Get(), D3D_DRIVER_TYPE_UNKNOWN, nullptr, 0, nullptr, 0, D3D11_SDK_VERSION, &dev_, nullptr, &ctx_))) return;
        out1->DuplicateOutput(dev_.Get(), &dup_);
        return;
      }
    }
  }

  void drop() {
    dup_.Reset();
    stage_.Reset();
    ctx_.Reset();
    dev_.Reset();
  }

  bool from_dup(int w, int h) {
    DXGI_OUTDUPL_FRAME_INFO info{};
    ComPtr<IDXGIResource> res;
    const HRESULT hr = dup_->AcquireNextFrame(0, &info, &res);
    if (hr == DXGI_ERROR_WAIT_TIMEOUT) return false;
    if (FAILED(hr)) {
      drop();
      duplicate();  // the screen changed how it's shown; GDI if it doesn't come back
      return false;
    }
    bool got = false;
    ComPtr<ID3D11Texture2D> tex;
    if (info.LastPresentTime.QuadPart != 0 && SUCCEEDED(res.As(&tex))) {
      D3D11_TEXTURE2D_DESC d{};
      tex->GetDesc(&d);
      if (d.Format == DXGI_FORMAT_B8G8R8A8_UNORM && int(d.Width) == w && int(d.Height) == h) {
        if (!stage_) {
          d.Usage = D3D11_USAGE_STAGING;
          d.BindFlags = 0;
          d.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
          d.MiscFlags = 0;
          d.MipLevels = d.ArraySize = 1;
          dev_->CreateTexture2D(&d, nullptr, &stage_);
        }
        D3D11_MAPPED_SUBRESOURCE map{};
        if (stage_) {
          ctx_->CopyResource(stage_.Get(), tex.Get());
          if (SUCCEEDED(ctx_->Map(stage_.Get(), 0, D3D11_MAP_READ, 0, &map))) {
            for (int y = 0; y < h; y++) memcpy(clean_.data() + size_t(y) * w * 4, static_cast<uint8_t*>(map.pData) + size_t(y) * map.RowPitch, size_t(w) * 4);
            ctx_->Unmap(stage_.Get(), 0);
            got = true;
          }
        }
      } else {
        // Another color format (HDR): GDI gives ordinary colors.
        dup_->ReleaseFrame();
        drop();
        return false;
      }
    }
    if (dup_) dup_->ReleaseFrame();
    return got;
  }

  bool from_gdi(int w, int h) {
    HDC s = GetDC(nullptr);
    const BOOL ok = BitBlt(dc_, 0, 0, w, h, s, cur_.left, cur_.top, SRCCOPY | CAPTUREBLT);
    ReleaseDC(nullptr, s);
    GdiFlush();
    if (!ok || memcmp(clean_.data(), bits_, clean_.size()) == 0) return false;
    memcpy(clean_.data(), bits_, clean_.size());
    return true;
  }

  void give(Frame* f, int w, int h) {
    f->data = bits_;
    f->stride = w * 4;
    f->w = w;
    f->h = h;
  }

  std::mutex m_;
  std::vector<Mon> mons_;
  int at_ = 0, n_ = 0, buttons_ = 0;
  RECT cur_{0, 0, 0, 0};
  HDC dc_ = nullptr;
  HBITMAP bmp_ = nullptr;
  uint8_t* bits_ = nullptr;
  std::vector<uint8_t> clean_;
  bool fresh_ = true, had_ = false;
  POINT pos_{};
  HCURSOR cursor_ = nullptr;
  ComPtr<ID3D11Device> dev_;
  ComPtr<ID3D11DeviceContext> ctx_;
  ComPtr<IDXGIOutputDuplication> dup_;
  ComPtr<ID3D11Texture2D> stage_;
  std::map<uint32_t, WORD> held_;
};

}  // namespace

Source* make_source(bool, const char*) { return new Win(); }

// 1 while Windows is locked.
FLS_API int32_t fls_locked() {
  WTSINFOEXW* info = nullptr;
  DWORD size = 0;
  if (!WTSQuerySessionInformationW(WTS_CURRENT_SERVER_HANDLE, WTS_CURRENT_SESSION, WTSSessionInfoEx, reinterpret_cast<LPWSTR*>(&info), &size) || info == nullptr) return 0;
  const bool locked = info->Level == 1 && info->Data.WTSInfoExLevel1.SessionFlags == WTS_SESSIONSTATE_LOCK;
  WTSFreeMemory(info);
  return locked ? 1 : 0;
}
