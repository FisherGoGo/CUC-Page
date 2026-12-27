#include "campus_bridge.h"

#include <flutter/method_channel.h>
#include <flutter/standard_method_codec.h>
#include <shellapi.h>
#include <wrl.h>

#include <algorithm>
#include <climits>
#include <memory>
#include <string>
#include <utility>

#include "WebView2.h"
#include "campus_store.h"
#include "campus_session.h"

namespace {
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using Value = flutter::EncodableValue;
using Map = flutter::EncodableMap;
using Result = std::shared_ptr<flutter::MethodResult<Value>>;
using Call = flutter::MethodCall<Value>;

template <typename T>
const T* Arg(const Call& call, const char* key) {
  const auto* args = call.arguments() ? std::get_if<Map>(call.arguments()) : nullptr;
  if (!args) return nullptr;
  auto it = args->find(Value(key));
  return it == args->end() ? nullptr : std::get_if<T>(&it->second);
}

std::wstring Wide(const std::string& value) {
  if (value.empty() || value.find('\0') != std::string::npos ||
      value.size() > static_cast<size_t>(INT_MAX)) return {};
  const int count = static_cast<int>(value.size());
  const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                      value.data(), count, nullptr, 0);
  std::wstring out(size, 0);
  if (size) MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, value.data(),
                                count, out.data(), size);
  return out;
}

bool IsActivityNumber(const std::string* value) {
  return value && !value->empty() && value->size() <= 20 &&
         value->front() != '0' &&
         value->find_first_not_of("0123456789") == std::string::npos;
}

// Unlike the runner's command-line helper, sync responses can exceed 32 KiB.
std::string Utf8(PCWSTR value) {
  if (!value) return {};
  const int size = WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, value, -1,
                                       nullptr, 0, nullptr, nullptr);
  if (!size) return {};
  std::string out(size, 0);
  WideCharToMultiByte(CP_UTF8, WC_ERR_INVALID_CHARS, value, -1, out.data(),
                      size, nullptr, nullptr);
  out.pop_back();
  return out;
}

// Only accept literal, canonical HTTPS authority components. Reject userinfo,
// non-standard ports, escape sequences and backslashes in the authority.
std::wstring Origin(const std::wstring& url) {
  if (url.compare(0, 8, L"https://") != 0) return {};
  auto host = url.substr(8, url.find_first_of(L"/?#", 8) - 8);
  if (host.size() >= 4 && host.compare(host.size() - 4, 4, L":443") == 0) {
    host.resize(host.size() - 4);
  }
  if (host.empty() || host.front() == L'.' ||
      host.find(L"..") != std::wstring::npos ||
      host.find_first_not_of(L"abcdefghijklmnopqrstuvwxyz0123456789-.") !=
          std::wstring::npos) return {};
  if (host == L"cuc.edu.cn" ||
      (host.size() > 11 && host.compare(host.size() - 11, 11, L".cuc.edu.cn") == 0) ||
      host == L"open.weixin.qq.com" || host == L"login.weixin.qq.com" ||
      host == L"mp.weixin.qq.com" || host == L"open.work.weixin.qq.com" ||
      host == L"login.work.weixin.qq.com") return L"https://" + host;
  return {};
}

std::wstring Current(ICoreWebView2* web) {
  LPWSTR source = nullptr;
  if (!web || FAILED(web->get_Source(&source)) || !source) return {};
  auto origin = Origin(source);
  CoTaskMemFree(source);
  return origin;
}
}  // namespace

class CampusBridge : public std::enable_shared_from_this<CampusBridge> {
 public:
  CampusBridge(HWND owner, flutter::BinaryMessenger* messenger)
      : owner_(owner),
        channel_(messenger, "cn.cuchelper/campus",
                 &flutter::StandardMethodCodec::GetInstance()) {}

  ~CampusBridge() {
    channel_.SetMethodCallHandler(nullptr);
    CloseBrowser();
    if (popup_) DestroyWindow(popup_);
  }

  void Listen() {
    channel_.SetMethodCallHandler(
        [weak = weak_from_this()](const Call& call,
                                  std::unique_ptr<flutter::MethodResult<Value>> reply) {
          auto self = weak.lock();
          if (!self) return;
          Result result(std::move(reply));
          try {
            self->Handle(call, result);
          } catch (...) {
            result->Error("webview_failed");
          }
        });
  }

 private:
  HWND owner_;
  HWND popup_ = nullptr;
  flutter::MethodChannel<Value> channel_;
  CampusStore store_;
  ComPtr<ICoreWebView2Environment> environment_;
  ComPtr<ICoreWebView2Controller> controller_;
  ComPtr<ICoreWebView2_18> view_;
  ComPtr<ICoreWebView2Profile2> profile_;
  Result clearing_;
  Result session_;
  UINT64 operation_ = 0;
  bool navigated_ = false, restored_ = false;
  static constexpr UINT_PTR kSessionTimer = 39;
  std::wstring pending_;
  bool creating_ = false, visible_ = false;
  bool ready_ = false, failed_ = false, cancelled_ = false;
  UINT64 navigation_ = 0, generation_ = 0;

  void Handle(const Call& call, const Result& result) {
    const auto& method = call.method_name();
    const bool restoring = method == "restoreSession";
    const bool saving = method == "saveSession";
    if ((restoring || saving) && (clearing_ || session_ || !store_.Open() ||
                                 store_.NeedsClear())) {
      return result->Success(Value("unavailable"));
    }
    if (clearing_) return result->Error("busy");
    if (method == "state") {
      const auto origin = ready_ ? Current(view_.Get()) : std::wstring();
      return result->Success(Value(Map{
          {Value("origin"), Value(Utf8(origin.c_str()))},
          {Value("ready"), Value(ready_ && !origin.empty())},
          {Value("cancelled"), Value(cancelled_)},
          {Value("failed"), Value(failed_)}}));
    }
    const auto visible = Arg<bool>(call, "visible");
    if (method == "show") {
      Display(visible && *visible && !cancelled_);
      return result->Success();
    }
    if (!store_.Open()) return result->Error("cache_failed");
    if (method == "clear") {
      // The marker is durable before closing the view or waiting for the
      // asynchronous browser purge. An interrupted purge cannot be restored.
      const bool initiated = store_.BeginClear();
      cancelled_ = true;
      pending_.clear();
      Display(false);
      CloseBrowser();
      if (!initiated) return result->Error("clear_failed");
      clearing_ = result;
      EnsureView();
      return;
    }
    if (store_.NeedsClear()) return result->Error("clear_failed");
#ifdef _DEBUG
    // This profile can never navigate to the network. The fixtures use only
    // fixed synthetic values. There is no inspection API for any real profile.
    if (store_.SyntheticSession()) {
      if (method == "navigate" || method == "eval" || method == "openActivity" ||
          method == "openService") {
        return result->Error("blocked");
      }
      if (method == "seedFixture" || method == "removeFixture") {
        return result->Success(Value(InstallSessionFixture(
            view_.Get(), store_, method == "seedFixture")));
      }
      if (method == "verifyFixture" && !session_) {
        session_ = result;
        return Session(SessionAction::verifyFixture);
      }
      if (method == "interruptFixture") {
        return result->Success(Value(store_.BeginClear()));
      }
    }
#endif
    if (restoring) {
      if (navigated_ || restored_) return result->Success(Value("unavailable"));
      restored_ = true;
      session_ = result;
      EnsureView();
      if (popup_ && session_) SetTimer(popup_, kSessionTimer, 15000, nullptr);
      return;
    }
    if (saving) {
      const auto site = Arg<std::string>(call, "site");
      const auto* endpoint = site ? campus::BusinessSite(*site) : nullptr;
      if (!endpoint) return result->Success(Value("unavailable"));
      bool eligible = ready_ && Current(view_.Get()) == endpoint->Origin();
#ifdef _DEBUG
      eligible = eligible || store_.SyntheticSession();
#endif
      if (!eligible) return result->Success(Value("unavailable"));
      session_ = result;
      return Session(endpoint->action);
    }
    if (method == "readCache") {
      std::optional<std::string> value;
      if (!store_.Read(value)) return result->Error("cache_failed");
      if (value) return result->Success(Value(std::move(*value)));
      return result->Success();
    }
    if (method == "writeCache") {
      auto value = Arg<std::string>(call, "value");
      if (!value || !store_.Write(*value)) return result->Error("cache_failed");
      return result->Success();
    }
    if (method == "openService") {
      const auto service = Arg<std::string>(call, "service");
      const auto entry = service ? campus::ServiceUrl(*service) : nullptr;
      if (!entry) return result->Error("invalid_argument");
      std::wstring target(entry);
      if (const auto lab = Arg<std::string>(call, "labId")) {
        if (*service != "labs" || lab->empty() || lab->size() > 20 ||
            lab->find_first_not_of("0123456789") != std::string::npos) {
          return result->Error("invalid_argument");
        }
        target = L"https://lemdsys.cuc.edu.cn/App/model/LabOpen/Lab_detail.html?SYSBH=" +
                 Wide(*lab) + L"&opentype=1";
      }
      const auto opened = ShellExecuteW(owner_, L"open", target.c_str(),
                                        nullptr, nullptr, SW_SHOWNORMAL);
      if (reinterpret_cast<INT_PTR>(opened) <= 32) return result->Error("no_browser");
      return result->Success();
    }
    if (method == "openActivity") {
      // The OS receives a canonical LMS route, never an address from a file,
      // a response, or the embedded browser's authenticated session.
      const auto course = Arg<std::string>(call, "courseId");
      const auto activity = Arg<std::string>(call, "activityId");
      const auto lms = campus::BusinessSite("lms");
      if (!lms || !IsActivityNumber(course) || !IsActivityNumber(activity)) {
        return result->Error("invalid_argument");
      }
      const auto target = lms->Origin() + L"/course/" + Wide(*course) +
                          L"/learning-activity#/" + Wide(*activity);
      const auto opened = ShellExecuteW(owner_, L"open", target.c_str(),
                                        nullptr, nullptr, SW_SHOWNORMAL);
      if (reinterpret_cast<INT_PTR>(opened) <= 32) return result->Error("no_browser");
      return result->Success();
    }
    if (method == "navigate") {
      auto url = Arg<std::string>(call, "url");
      auto target = url ? Wide(*url) : std::wstring();
      if (Origin(target).empty()) return result->Error("invalid_argument");
      FinishSession("unavailable");
      navigated_ = true;
      ++generation_;
      if (view_) view_->Stop();
      navigation_ = 0;
      ready_ = failed_ = cancelled_ = false;
      pending_ = std::move(target);
      visible_ = visible && *visible;
      EnsureView();
      return result->Success();
    }
    if (method == "eval") {
      const auto host = Arg<std::string>(call, "origin");
      const auto source = Arg<std::string>(call, "script");
      const std::wstring origin = host ? Wide(*host) : std::wstring();
      if (!ready_ || !campus::ReaderAllowed(origin) || Current(view_.Get()) != origin) {
        return result->Error("wrong_origin");
      }
      const auto script = source ? Wide(*source) : std::wstring();
      if (script.empty()) return result->Error("invalid_argument");
      Execute(origin, script, result);
      return;
    }
    result->NotImplemented();
  }

  void Execute(const std::wstring& origin, const std::wstring& script,
               const Result& reply) {
    // Navigation can race ExecuteScript. Guard both inside the document and
    // again when handling its asynchronous result. No JS-to-native bridge.
    const std::wstring wrapped = L"(()=>{if(location.origin!=='" + origin +
        L"')return null;return (\n" + script + L"\n);})()";
    auto completed = Callback<ICoreWebView2ExecuteScriptCompletedHandler>(
        [weak = weak_from_this(), epoch = generation_, origin, reply]
        (HRESULT status, LPCWSTR value) -> HRESULT {
          auto self = weak.lock();
          if (!self) return S_OK;
          if (!self->ready_ || epoch != self->generation_ ||
              origin != Current(self->view_.Get())) {
            reply->Error("cancelled");
          } else if (FAILED(status) || !value) {
            reply->Error("webview_failed");
          } else {
            reply->Success(Value(Utf8(value)));
          }
          return S_OK;
        });
    if (FAILED(view_->ExecuteScript(wrapped.c_str(), completed.Get()))) {
      reply->Error("webview_failed");
    }
  }

  void FinishSession(const char* status) {
    if (!session_) return;
    ++operation_;
    if (popup_) KillTimer(popup_, kSessionTimer);
    auto reply = std::move(session_);
    reply->Success(Value(status));
  }

  void Session(SessionAction action) {
    if (!view_) return FinishSession("unavailable");
    const auto id = ++operation_;
    auto weak = weak_from_this();
    SetTimer(popup_, kSessionTimer, 15000, nullptr);
    try {
      StartCampusSession(view_.Get(), store_, action,
          [weak, id]() {
            auto self = weak.lock();
            return self && self->operation_ == id && self->session_ && !self->clearing_;
          },
          [weak, id](const char* status) {
            auto self = weak.lock();
            if (self && self->operation_ == id) self->FinishSession(status);
          });
    } catch (...) {
      FinishSession("unavailable");
    }
  }

  void CloseBrowser() {
    FinishSession("unavailable");
    ++generation_;
    ready_ = false;
    navigation_ = 0;
    if (view_) view_->Stop();
    if (controller_) controller_->Close();
    view_.Reset();
    profile_.Reset();
    controller_.Reset();
  }

  void ClearDone(bool ok) {
    auto result = std::move(clearing_);
    if (!result) return;
    if (ok && store_.EndClear()) {
      result->Success();
    } else {
      result->Error("clear_failed");
    }
  }

  void Fail() {
    creating_ = false;
    ready_ = false;
    failed_ = true;
    pending_.clear();
    Display(false);
    CloseBrowser();
    ClearDone(false);
  }

  static LRESULT CALLBACK WindowProc(HWND hwnd, UINT message, WPARAM w, LPARAM l) {
    auto* self = reinterpret_cast<CampusBridge*>(
        GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (message == WM_NCCREATE) {
      auto params = reinterpret_cast<CREATESTRUCTW*>(l);
      SetWindowLongPtrW(hwnd, GWLP_USERDATA,
                        reinterpret_cast<LONG_PTR>(params->lpCreateParams));
    } else if (self && message == WM_TIMER && w == kSessionTimer) {
      self->FinishSession("unavailable");
      return 0;
    } else if (self && message == WM_CLOSE) {
      self->cancelled_ = true;
      self->pending_.clear();
      self->Display(false);
      self->CloseBrowser();
      return 0;
    } else if (self && message == WM_SIZE && self->controller_) {
      RECT bounds{};
      GetClientRect(hwnd, &bounds);
      self->controller_->put_Bounds(bounds);
    } else if (self && message == WM_MOVE && self->controller_) {
      self->controller_->NotifyParentWindowPositionChanged();
    } else if (message == WM_DPICHANGED) {
      auto r = reinterpret_cast<const RECT*>(l);
      SetWindowPos(hwnd, nullptr, r->left, r->top, r->right - r->left,
                   r->bottom - r->top, SWP_NOZORDER | SWP_NOACTIVATE);
      return 0;
    }
    return DefWindowProcW(hwnd, message, w, l);
  }

  bool CreatePopup() {
    WNDCLASSW cls{};
    cls.hInstance = GetModuleHandleW(nullptr);
    cls.lpfnWndProc = WindowProc;
    cls.lpszClassName = L"CUCHelperCampusLogin";
    cls.hCursor = LoadCursorW(nullptr, IDC_ARROW);
    cls.hbrBackground = GetSysColorBrush(COLOR_WINDOW);
    if (!RegisterClassW(&cls) && GetLastError() != ERROR_CLASS_ALREADY_EXISTS) {
      return false;
    }
    MONITORINFO screen{};
    screen.cbSize = sizeof(screen);
    if (!GetMonitorInfoW(MonitorFromWindow(owner_, MONITOR_DEFAULTTONEAREST),
                         &screen)) return false;
    const auto area = screen.rcWork;
    const int dpi = static_cast<int>(GetDpiForWindow(owner_));
    const int width = (std::min<int>)(area.right - area.left, MulDiv(1040, dpi, 96));
    const int height = (std::min<int>)(area.bottom - area.top, MulDiv(780, dpi, 96));
    popup_ = CreateWindowExW(0, cls.lpszClassName, L"\u4F20\u9875 CUC-Page",
                            WS_OVERLAPPEDWINDOW | WS_CLIPCHILDREN,
                            (area.left + area.right - width) / 2,
                            (area.top + area.bottom - height) / 2, width, height,
                            owner_, nullptr, cls.hInstance, this);
    return popup_ != nullptr;
  }

  void Display(bool visible) {
    visible_ = visible;
    if (!popup_) return;
    if (controller_) controller_->put_IsVisible(visible);
    ShowWindow(popup_, visible ? SW_SHOW : SW_HIDE);
    if (visible) {
      SetForegroundWindow(popup_);
      if (controller_) {
        controller_->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);
      }
    }
  }

  void EnsureView() {
    if (creating_) return;
    if (view_) return RunPending();
    if (!popup_ && !CreatePopup()) return Fail();
    creating_ = true;
    if (environment_) return CreateController();
    auto callback = Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
        [weak = weak_from_this()](HRESULT status, ICoreWebView2Environment* env) -> HRESULT {
          auto self = weak.lock();
          if (!self) return S_OK;
          if (FAILED(status) || !env) {
            self->Fail();
          } else {
            self->environment_ = env;
            self->CreateController();
          }
          return S_OK;
        });
    if (FAILED(CreateCoreWebView2EnvironmentWithOptions(
            nullptr, store_.WebData().c_str(), nullptr, callback.Get()))) Fail();
  }

  void CreateController() {
    auto callback = Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
        [weak = weak_from_this()](HRESULT status, ICoreWebView2Controller* ctrl) -> HRESULT {
          auto self = weak.lock();
          if (!self) return S_OK;
          self->creating_ = false;
          if (FAILED(status) || !ctrl || !self->Configure(ctrl)) {
            self->Fail();
          } else {
            self->RunPending();
          }
          return S_OK;
        });
    if (FAILED(environment_->CreateCoreWebView2Controller(popup_, callback.Get()))) {
      environment_.Reset();
      Fail();
    }
  }

  void RunPending() {
    if (clearing_) {
      // The old controller was closed before starting this operation. Only
      // an empty profile page is alive while storage and cookies are erased.
      auto done = Callback<ICoreWebView2ClearBrowsingDataCompletedHandler>(
          [weak = weak_from_this()](HRESULT hr) -> HRESULT {
            if (auto self = weak.lock()) self->ClearDone(SUCCEEDED(hr));
            return S_OK;
          });
      if (FAILED(profile_->ClearBrowsingDataAll(done.Get()))) ClearDone(false);
      return;
    }
    if (session_) return Session(SessionAction::restore);
    if (pending_.empty() || cancelled_) return;
    auto target = std::move(pending_);
    pending_.clear();
    if (FAILED(view_->Navigate(target.c_str()))) return Fail();
    Display(visible_);
  }

  HRESULT Starting(ICoreWebView2NavigationStartingEventArgs* args) {
    FinishSession("unavailable");
    LPWSTR uri = nullptr;
    args->get_Uri(&uri);
    const auto origin = uri ? Origin(uri) : std::wstring();
    CoTaskMemFree(uri);
    ++generation_;
    ready_ = false;
    args->get_NavigationId(&navigation_);
    failed_ = origin.empty() && !cancelled_;
    if (cancelled_ || failed_) return args->put_Cancel(TRUE);
    const auto title = L"\u4F20\u9875 CUC-Page  |  " + origin;
    SetWindowTextW(popup_, title.c_str());
    return S_OK;
  }

  HRESULT Completed(ICoreWebView2NavigationCompletedEventArgs* args) {
    UINT64 id = 0;
    args->get_NavigationId(&id);
    if (id != navigation_ || cancelled_ || !id) return S_OK;
    BOOL ok = FALSE;
    args->get_IsSuccess(&ok);
    ready_ = ok && !Current(view_.Get()).empty();
    failed_ = !ready_;
    return S_OK;
  }

  bool Configure(ICoreWebView2Controller* ctrl) {
    controller_ = ctrl;
    RECT bounds{};
    GetClientRect(popup_, &bounds);
    controller_->put_Bounds(bounds);
    controller_->put_IsVisible(FALSE);
    ComPtr<ICoreWebView2> base;
    ComPtr<ICoreWebView2Settings> settings;
    ComPtr<ICoreWebView2Settings4> config;
    ComPtr<ICoreWebView2Profile> profile;
    if (FAILED(ctrl->get_CoreWebView2(&base)) || FAILED(base.As(&view_)) ||
        FAILED(view_->get_Settings(&settings)) || FAILED(settings.As(&config)) ||
        FAILED(view_->get_Profile(&profile)) || FAILED(profile.As(&profile_)) ||
        FAILED(config->put_AreDevToolsEnabled(FALSE)) ||
        FAILED(config->put_IsPasswordAutosaveEnabled(FALSE)) ||
        FAILED(config->put_IsGeneralAutofillEnabled(FALSE)) ||
        FAILED(config->put_AreDefaultContextMenusEnabled(FALSE)) ||
        FAILED(config->put_AreBrowserAcceleratorKeysEnabled(FALSE)) ||
        FAILED(config->put_AreHostObjectsAllowed(FALSE)) ||
        FAILED(config->put_IsWebMessageEnabled(FALSE)) ||
        FAILED(config->put_AreDefaultScriptDialogsEnabled(FALSE)) ||
        FAILED(config->put_IsStatusBarEnabled(FALSE))) return false;

    // These handlers live exactly as long as this controller. None retains a
    // strong reference to the bridge or exposes any message port to the page.
    EventRegistrationToken token{};
    auto starting = Callback<ICoreWebView2NavigationStartingEventHandler>(
        [weak = weak_from_this()](ICoreWebView2*,
            ICoreWebView2NavigationStartingEventArgs* args) -> HRESULT {
          if (auto self = weak.lock()) return self->Starting(args);
          return args->put_Cancel(TRUE);
        });
    auto completed = Callback<ICoreWebView2NavigationCompletedEventHandler>(
        [weak = weak_from_this()](ICoreWebView2*,
            ICoreWebView2NavigationCompletedEventArgs* args) -> HRESULT {
          if (auto self = weak.lock()) return self->Completed(args);
          return S_OK;
        });
    auto popup = Callback<ICoreWebView2NewWindowRequestedEventHandler>(
        [](ICoreWebView2*, ICoreWebView2NewWindowRequestedEventArgs* e) {
          return e->put_Handled(TRUE);
        });
    auto scheme = Callback<ICoreWebView2LaunchingExternalUriSchemeEventHandler>(
        [](ICoreWebView2*, ICoreWebView2LaunchingExternalUriSchemeEventArgs* e) {
          return e->put_Cancel(TRUE);
        });
    auto tls = Callback<ICoreWebView2ServerCertificateErrorDetectedEventHandler>(
        [](ICoreWebView2*, ICoreWebView2ServerCertificateErrorDetectedEventArgs* e) {
          return e->put_Action(COREWEBVIEW2_SERVER_CERTIFICATE_ERROR_ACTION_CANCEL);
        });
    auto download = Callback<ICoreWebView2DownloadStartingEventHandler>(
        [](ICoreWebView2*, ICoreWebView2DownloadStartingEventArgs* e) {
          e->put_Handled(TRUE);
          return e->put_Cancel(TRUE);
        });
    auto permission = Callback<ICoreWebView2PermissionRequestedEventHandler>(
        [](ICoreWebView2*, ICoreWebView2PermissionRequestedEventArgs* e) {
          return e->put_State(COREWEBVIEW2_PERMISSION_STATE_DENY);
        });
    auto failed = Callback<ICoreWebView2ProcessFailedEventHandler>(
        [weak = weak_from_this()](ICoreWebView2*,
            ICoreWebView2ProcessFailedEventArgs*) -> HRESULT {
          if (auto self = weak.lock()) {
            self->failed_ = true;
            self->ready_ = false;
            self->environment_.Reset();
            self->CloseBrowser();
            self->ClearDone(false);
          }
          return S_OK;
        });
    return SUCCEEDED(view_->add_NavigationStarting(starting.Get(), &token)) &&
           SUCCEEDED(view_->add_NavigationCompleted(completed.Get(), &token)) &&
           SUCCEEDED(view_->add_NewWindowRequested(popup.Get(), &token)) &&
           SUCCEEDED(view_->add_LaunchingExternalUriScheme(scheme.Get(), &token)) &&
           SUCCEEDED(view_->add_ServerCertificateErrorDetected(tls.Get(), &token)) &&
           SUCCEEDED(view_->add_DownloadStarting(download.Get(), &token)) &&
           SUCCEEDED(view_->add_PermissionRequested(permission.Get(), &token)) &&
           SUCCEEDED(view_->add_ProcessFailed(failed.Get(), &token));
  }
};

std::shared_ptr<CampusBridge> RegisterCampusBridge(
    HWND owner, flutter::BinaryMessenger* messenger) {
  auto bridge = std::make_shared<CampusBridge>(owner, messenger);
  bridge->Listen();
  return bridge;
}
