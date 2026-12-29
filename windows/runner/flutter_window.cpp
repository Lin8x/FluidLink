#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "resource.h"

namespace {
constexpr UINT kRingMessage = WM_APP + 77;

std::string TextArg(const flutter::EncodableValue* args, const char* name) {
  if (const auto* map = std::get_if<flutter::EncodableMap>(args)) {
    const auto it = map->find(flutter::EncodableValue(name));
    if (it != map->end()) {
      if (const auto* s = std::get_if<std::string>(&it->second)) {
        return *s;
      }
    }
  }
  return "";
}

std::wstring Wide(const std::string& s) {
  std::wstring wide;
  const int size = MultiByteToWideChar(
      CP_UTF8, 0, s.data(), static_cast<int>(s.size()), nullptr, 0);
  if (size > 0) {
    wide.resize(size);
    MultiByteToWideChar(CP_UTF8, 0, s.data(), static_cast<int>(s.size()),
                        wide.data(), size);
  }
  return wide;
}
}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  ring_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "fluidlink/ring",
      &flutter::StandardMethodCodec::GetInstance());
  ring_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "show") {
      result->Success(flutter::EncodableValue(
          ShowRing(TextArg(call.arguments(), "title"))));
    } else if (call.method_name() == "hide") {
      HideRing();
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  pill_ = std::make_unique<Pill>([this] {
    if (pill_channel_) pill_channel_->InvokeMethod("stop", nullptr);
  });
  pill_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "fluidlink/pill",
          &flutter::StandardMethodCodec::GetInstance());
  pill_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() == "show") {
      pill_->Show(Wide(TextArg(call.arguments(), "text")));
      result->Success();
    } else if (call.method_name() == "hide") {
      pill_->Hide();
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

bool FlutterWindow::ShowRing(const std::string& title) {
  HideRing();
  ring_icon_ = {};
  ring_icon_.cbSize = sizeof(ring_icon_);
  ring_icon_.hWnd = GetHandle();
  ring_icon_.uID = 1;
  ring_icon_.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP | NIF_SHOWTIP;
  ring_icon_.uCallbackMessage = kRingMessage;
  ring_icon_.hIcon =
      LoadIconW(GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON));
  wcsncpy_s(ring_icon_.szTip, L"Ringing. Click to stop", _TRUNCATE);
  if (!Shell_NotifyIconW(NIM_ADD, &ring_icon_)) {
    return false;
  }
  ring_shown_ = true;
  ring_icon_.uVersion = NOTIFYICON_VERSION_4;
  Shell_NotifyIconW(NIM_SETVERSION, &ring_icon_);

  const std::wstring wide = Wide(title);
  ring_icon_.uFlags |= NIF_INFO;
  // The ringing is the sound.
  ring_icon_.dwInfoFlags = NIIF_INFO | NIIF_NOSOUND;
  wcsncpy_s(ring_icon_.szInfoTitle, wide.c_str(), _TRUNCATE);
  wcsncpy_s(ring_icon_.szInfo, L"Click here to stop ringing.", _TRUNCATE);
  return Shell_NotifyIconW(NIM_MODIFY, &ring_icon_) != FALSE;
}

void FlutterWindow::HideRing() {
  if (ring_shown_) {
    Shell_NotifyIconW(NIM_DELETE, &ring_icon_);
    ring_shown_ = false;
  }
}

void FlutterWindow::OnDestroy() {
  HideRing();
  ring_ = nullptr;
  pill_channel_ = nullptr;
  pill_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == kRingMessage) {
    const UINT event = LOWORD(lparam);
    if (ring_ && (event == NIN_BALLOONUSERCLICK || event == NIN_SELECT ||
                  event == NIN_KEYSELECT)) {
      ring_->InvokeMethod("stop", nullptr);
    }
    return 0;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
