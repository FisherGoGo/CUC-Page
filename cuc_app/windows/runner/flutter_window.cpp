#include "flutter_window.h"

#include <flutter/standard_method_codec.h>
#include <optional>

#include "flutter/generated_plugin_registrant.h"

using WindowResult = flutter::MethodResult<flutter::EncodableValue>;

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
  window_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "cn.cuchelper/window",
      &flutter::StandardMethodCodec::GetInstance());
  window_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<WindowResult> result) {
        const auto hwnd = GetHandle();
        const auto& action = call.method_name();
        if (action == "maximized") {
          return result->Success(flutter::EncodableValue(IsZoomed(hwnd) != FALSE));
        }
        // Post rather than send: the OS move loop can block until button-up,
        // and closing the window tears down the engine that owns this reply.
        if (action == "move" || action == "menu") {
          POINT p{};
          GetCursorPos(&p);
          ReleaseCapture();
          PostMessage(hwnd, action == "move" ? WM_NCLBUTTONDOWN : WM_NCRBUTTONUP,
                      HTCAPTION, MAKELPARAM(p.x, p.y));
        } else if (action == "minimize") {
          PostMessage(hwnd, WM_SYSCOMMAND, SC_MINIMIZE, 0);
        } else if (action == "toggleMaximize") {
          PostMessage(hwnd, WM_SYSCOMMAND,
                      IsZoomed(hwnd) ? SC_RESTORE : SC_MAXIMIZE, 0);
        } else if (action == "close") {
          PostMessage(hwnd, WM_CLOSE, 0, 0);
        } else {
          return result->NotImplemented();
        }
        result->Success();
      });
  campus_ = RegisterCampusBridge(GetHandle(), flutter_controller_->engine()->messenger());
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

void FlutterWindow::OnDestroy() {
  if (window_) {
    window_->SetMethodCallHandler(nullptr);
    window_.reset();
  }
  campus_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
    case WM_SIZE:
      if (window_ && (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED)) {
        const bool zoomed = wparam == SIZE_MAXIMIZED;
        if (zoomed != maximized_) {
          maximized_ = zoomed;
          window_->InvokeMethod("maximized",
              std::make_unique<flutter::EncodableValue>(zoomed));
        }
      }
      break;
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
