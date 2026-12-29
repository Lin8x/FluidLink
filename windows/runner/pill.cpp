#include "pill.h"

#include <windowsx.h>

#include <algorithm>

namespace {
constexpr wchar_t kClass[] = L"FluidLinkPill";
constexpr UINT_PTR kTimer = 1;
}  // namespace

void Pill::Show(const std::wstring& text) {
  text_ = text;
  if (!window_) {
    WNDCLASSW c = {};
    c.lpfnWndProc = Proc;
    c.hInstance = GetModuleHandleW(nullptr);
    c.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    c.lpszClassName = kClass;
    RegisterClassW(&c);  // fails harmlessly the second time
    // It never takes the keyboard away from what the phone types into.
    window_ = CreateWindowExW(
        WS_EX_TOPMOST | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE, kClass,
        L"FluidLink", WS_POPUP, 0, 0, 10, 10, nullptr, nullptr, c.hInstance,
        nullptr);
    if (!window_) return;
    SetWindowLongPtrW(window_, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
    SetTimer(window_, kTimer, 2000, nullptr);
  }
  Place();
  ShowWindow(window_, SW_SHOWNOACTIVATE);
  InvalidateRect(window_, nullptr, TRUE);
}

void Pill::Hide() {
  if (window_) {
    SetWindowLongPtrW(window_, GWLP_USERDATA, 0);
    DestroyWindow(window_);
  }
  window_ = nullptr;
  if (font_) DeleteObject(font_);
  font_ = nullptr;
}

// The top middle of the main screen, as wide as its words.
void Pill::Place() {
  const int dpi = static_cast<int>(GetDpiForWindow(window_));
  const auto px = [dpi](int v) { return MulDiv(v, dpi, 96); };
  if (font_) DeleteObject(font_);
  font_ = CreateFontW(-px(15), 0, 0, 0, FW_NORMAL, 0, 0, 0, DEFAULT_CHARSET, 0,
                      0, CLEARTYPE_QUALITY, 0, L"Segoe UI");
  HDC dc = GetDC(window_);
  HGDIOBJ old = SelectObject(dc, font_);
  SIZE s = {};
  GetTextExtentPoint32W(dc, text_.c_str(), static_cast<int>(text_.size()), &s);
  SelectObject(dc, old);
  ReleaseDC(window_, dc);
  const int screen = GetSystemMetrics(SM_CXSCREEN);
  const int h = px(40), b = px(64), gap = px(5);
  const int w = (std::min)(static_cast<int>(s.cx) + px(30) + b + gap, screen);
  stop_ = {w - b - gap, gap, w - gap, h - gap};
  SetWindowPos(window_, HWND_TOPMOST, (screen - w) / 2, px(8), w, h,
               SWP_NOACTIVATE);
}

void Pill::Paint() {
  PAINTSTRUCT ps;
  HDC dc = BeginPaint(window_, &ps);
  RECT r;
  GetClientRect(window_, &r);
  HBRUSH back = CreateSolidBrush(RGB(27, 27, 31));
  HBRUSH edge = CreateSolidBrush(RGB(85, 85, 92));
  HBRUSH red = CreateSolidBrush(RGB(179, 38, 30));
  FillRect(dc, &r, back);
  FrameRect(dc, &r, edge);
  FillRect(dc, &stop_, red);
  DeleteObject(back);
  DeleteObject(edge);
  DeleteObject(red);
  HGDIOBJ old = SelectObject(dc, font_);
  SetBkMode(dc, TRANSPARENT);
  SetTextColor(dc, RGB(255, 255, 255));
  RECT t = {stop_.top * 3, 0, stop_.left - stop_.top, r.bottom};
  DrawTextW(dc, text_.c_str(), -1, &t,
            DT_SINGLELINE | DT_VCENTER | DT_END_ELLIPSIS | DT_NOPREFIX);
  RECT b = stop_;
  DrawTextW(dc, L"Stop", -1, &b, DT_SINGLELINE | DT_VCENTER | DT_CENTER);
  SelectObject(dc, old);
  EndPaint(window_, &ps);
}

LRESULT CALLBACK Pill::Proc(HWND w, UINT m, WPARAM wp, LPARAM lp) {
  Pill* p = reinterpret_cast<Pill*>(GetWindowLongPtrW(w, GWLP_USERDATA));
  if (p) {
    switch (m) {
      case WM_PAINT:
        p->Paint();
        return 0;
      case WM_MOUSEACTIVATE:
        return MA_NOACTIVATE;
      case WM_DISPLAYCHANGE:
      case WM_DPICHANGED:
        p->Place();
        InvalidateRect(w, nullptr, TRUE);
        return 0;
      case WM_TIMER:  // other windows can also ask to be on top
        SetWindowPos(w, HWND_TOPMOST, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
        return 0;
      case WM_LBUTTONUP: {
        const POINT at = {GET_X_LPARAM(lp), GET_Y_LPARAM(lp)};
        if (PtInRect(&p->stop_, at)) p->on_stop_();
        return 0;
      }
    }
  }
  return DefWindowProcW(w, m, wp, lp);
}
