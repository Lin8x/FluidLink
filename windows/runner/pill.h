#ifndef RUNNER_PILL_H_
#define RUNNER_PILL_H_

#include <windows.h>

#include <functional>
#include <string>

// "Maya's phone is using this PC · Stop": a small bar above every other window
// for as long as a phone sees this computer (lib/core/pc_notice.dart).
class Pill {
 public:
  explicit Pill(std::function<void()> on_stop) : on_stop_(std::move(on_stop)) {}
  ~Pill() { Hide(); }
  void Show(const std::wstring& text);
  void Hide();

 private:
  static LRESULT CALLBACK Proc(HWND w, UINT m, WPARAM wp, LPARAM lp);
  void Place();
  void Paint();
  std::function<void()> on_stop_;
  std::wstring text_;
  HWND window_ = nullptr;
  HFONT font_ = nullptr;
  RECT stop_ = {};
};

#endif  // RUNNER_PILL_H_
