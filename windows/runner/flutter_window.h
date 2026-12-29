#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <shellapi.h>

#include <memory>
#include <string>

#include "pill.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // "... is ringing this computer": a notification, with an icon in the
  // notification area while it rings. Clicking either one stops it.
  bool ShowRing(const std::string& title);
  void HideRing();
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> ring_;
  NOTIFYICONDATAW ring_icon_ = {};
  bool ring_shown_ = false;

  // A phone sees this computer: the bar with Stop.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> pill_channel_;
  std::unique_ptr<Pill> pill_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
