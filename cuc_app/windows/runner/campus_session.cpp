#include "campus_session.h"

#include <windows.h>
#include <wrl.h>

#include <algorithm>
#include <cstdint>
#include <ctime>
#include <memory>
#include <optional>
#include <set>
#include <string_view>
#include <utility>
#include <vector>

#include "WebView2.h"
#include "campus_store.h"

namespace {
using Microsoft::WRL::Callback;
using Microsoft::WRL::ComPtr;
using SameSite = COREWEBVIEW2_COOKIE_SAME_SITE_KIND;
using Manager = ICoreWebView2CookieManager;

// Session slot zero is SSO. Only query explicitly configured landing pages.
using campus::kSites;

constexpr int64_t kLifetime = 7 * 24 * 60 * 60;
constexpr size_t kMaxRecords = 24;
constexpr uint32_t kMaxLength = 4096;

bool Allowed(size_t index, std::wstring name, const std::wstring& path,
             bool http_only, bool secure, bool explicit_domain) {
  // A positive list excludes QR state, CAS service tickets, passwords, user
  // preferences, routing/affinity, telemetry and any unknown cookie names.
  if (index >= std::size(kSites) || path.empty() || path.front() != L'/') {
    return false;
  }
  const std::wstring_view target = kSites[index].path;
  if (target.substr(0, path.size()) != path ||
      (target.size() != path.size() && path.back() != L'/' &&
       target[path.size()] != L'/')) return false;
  for (auto& ch : name) {
    if (ch >= L'A' && ch <= L'Z') ch = static_cast<wchar_t>(ch + L'a' - L'A');
  }
  if (name.rfind(L"__host-", 0) == 0) {
    if (!secure || explicit_domain || path != L"/") return false;
    name.erase(0, 7);
  } else if (name.rfind(L"__secure-", 0) == 0) {
    if (!secure) return false;
    name.erase(0, 9);
  }
  if (name == L"jsessionid" || name == L"session" || name == L"sessionid" ||
      name == L"session_id" || name == L"_session_id") return true;
  if (index == 0 && (name == L"tgc" || name == L"castgc")) return true;
  if (index == 1 && name == L"_weu") return true;
  if (!http_only) return false;
  if (name == L"sid") return true;
  for (PCWSTR blocked : {L"pass", L"pwd", L"ticket", L"qr", L"weixin",
                         L"wechat", L"scan", L"route", L"affinity", L"stat",
                         L"tracking", L"analytics", L"csrf", L"xsrf", L"captcha",
                         L"oauth", L"nonce", L"remember", L"credential"}) {
    if (name.find(blocked) != std::wstring::npos) return false;
  }
  if (!name.empty() && name.front() == L'_') name.erase(0, 1);
  const auto split = name.find_first_not_of(L"abcdefghijklmnopqrstuvwxyz0123456789");
  if (split == std::wstring::npos || !split ||
      (name[split] != L'_' && name[split] != L'-')) return false;
  const auto suffix = name.substr(split + 1);
  return suffix == L"session" || suffix == L"sessionid" ||
         suffix == L"session_id" || suffix == L"sid";
}

struct Entry {
  uint32_t site = 0;
  int64_t saved = 0;
  std::wstring name, path, value;
  BOOL secure = FALSE, http_only = FALSE;
  SameSite same_site = COREWEBVIEW2_COOKIE_SAME_SITE_KIND_LAX;
  bool explicit_domain = false;

  ~Entry() {
    if (!value.empty()) SecureZeroMemory(value.data(), sizeof(wchar_t) * value.size());
  }

  bool Valid() const {
    return Allowed(site, name, path, http_only != 0, secure != 0, explicit_domain) &&
           !value.empty() &&
           value.size() <= kMaxLength && name.size() <= kMaxLength &&
           path.size() <= kMaxLength &&
           same_site >= COREWEBVIEW2_COOKIE_SAME_SITE_KIND_NONE &&
           same_site <= COREWEBVIEW2_COOKIE_SAME_SITE_KIND_STRICT &&
           (secure || same_site != COREWEBVIEW2_COOKIE_SAME_SITE_KIND_NONE);
  }

  std::wstring Domain() const {
    return std::wstring(explicit_domain ? L"." : L"") + kSites[site].host;
  }

  bool Install(Manager* manager) const {
    ComPtr<ICoreWebView2Cookie> cookie;
    return Valid() &&
           SUCCEEDED(manager->CreateCookie(name.c_str(), value.c_str(),
                                           Domain().c_str(), path.c_str(), &cookie)) &&
           SUCCEEDED(cookie->put_IsSecure(secure)) &&
           SUCCEEDED(cookie->put_IsHttpOnly(http_only)) &&
           SUCCEEDED(cookie->put_SameSite(same_site)) &&
           SUCCEEDED(cookie->put_Expires(-1.0)) &&
           SUCCEEDED(manager->AddOrUpdateCookie(cookie.Get()));
  }
};

template <typename T>
void Append(std::string& data, T value) {
  data.append(reinterpret_cast<const char*>(&value), sizeof(T));
}

template <typename T>
bool Consume(std::string_view& data, T& value) {
  if (data.size() < sizeof(T)) return false;
  memcpy(&value, data.data(), sizeof(T));
  data.remove_prefix(sizeof(T));
  return true;
}

bool ConsumeString(std::string_view& data, std::wstring& value) {
  uint32_t length = 0;
  if (!Consume(data, length) || length > kMaxLength || !length) return false;
  const size_t bytes = length * sizeof(wchar_t);
  if (data.size() < bytes) return false;
  value.resize(length);
  memcpy(value.data(), data.data(), bytes);
  data.remove_prefix(bytes);
  return value.find(L'\0') == std::wstring::npos;
}

// The authenticated DPAPI envelope protects a versioned, bounded native-only
// format. No browser data is forwarded to the Flutter message codec.
bool Decode(std::string_view data, std::vector<Entry>& entries, bool& pruned,
            int64_t now = std::time(nullptr)) {
  uint32_t version = 0, count = 0;
  if (!Consume(data, version) || version != 1 || !Consume(data, count) ||
      count > kMaxRecords) return false;
  for (uint32_t i = 0; i < count; ++i) {
    Entry item;
    uint32_t flags = 0;
    if (!Consume(data, item.site) || !Consume(data, item.saved) ||
        !Consume(data, flags) || flags > 27 ||
        !ConsumeString(data, item.name) || !ConsumeString(data, item.path) ||
        !ConsumeString(data, item.value)) return false;
    item.secure = (flags & 1) != 0;
    item.http_only = (flags & 2) != 0;
    item.same_site = static_cast<SameSite>((flags & 15) >> 2);
    item.explicit_domain = (flags & 16) != 0;
    if (!item.Valid() || item.saved > now || item.saved <= now - kLifetime) {
      pruned = true;
    } else {
      entries.push_back(item);
    }
  }
  return data.empty();
}

bool Persist(CampusStore& store, const std::vector<Entry>& entries) {
  if (entries.empty()) return store.WriteSessions({});
  if (entries.size() > kMaxRecords) return false;
  std::string bytes;
  // Avoid reallocating partially populated buffers containing session material.
  bytes.reserve(256 * 1024);
  Append(bytes, uint32_t{1});
  Append(bytes, static_cast<uint32_t>(entries.size()));
  for (const auto& item : entries) {
    Append(bytes, item.site);
    Append(bytes, item.saved);
    Append(bytes, static_cast<uint32_t>((item.explicit_domain ? 16 : 0) |
                                      (item.same_site << 2) |
                                      (item.http_only ? 2 : 0) | (item.secure ? 1 : 0)));
    for (auto part : {&item.name, &item.path, &item.value}) {
      Append(bytes, static_cast<uint32_t>(part->size()));
      bytes.append(reinterpret_cast<const char*>(part->data()),
                   sizeof(wchar_t) * part->size());
    }
  }
  const bool ok = store.WriteSessions(bytes);
  SecureZeroMemory(bytes.data(), bytes.size());
  return ok;
}

template <typename Getter>
bool ReadString(ICoreWebView2Cookie* cookie, Getter getter, std::wstring& value) {
  LPWSTR raw = nullptr;
  if (FAILED((cookie->*getter)(&raw)) || !raw) return false;
  const auto size = wcsnlen(raw, kMaxLength + 1);
  if (size <= kMaxLength) value.assign(raw, size);
  SecureZeroMemory(raw, size * sizeof(wchar_t));
  CoTaskMemFree(raw);
  return size <= kMaxLength;
}

bool Collect(ICoreWebView2CookieList* list, uint32_t site, bool restore,
             std::vector<Entry>& records, std::set<std::wstring>& occupied) {
  UINT32 count = 0;
  if (!list || FAILED(list->get_Count(&count))) return false;
  for (UINT32 i = 0; i < count; ++i) {
    ComPtr<ICoreWebView2Cookie> cookie;
    if (FAILED(list->GetValueAtIndex(i, &cookie)) || !cookie) return false;
    Entry item;
    if (!ReadString(cookie.Get(), &ICoreWebView2Cookie::get_Name, item.name)) return false;
    if (restore) {
      // Existing records (including persistent or parent-domain records) take
      // priority. Their values are never needed by the restore path.
      occupied.insert(item.name);
      continue;
    }
    BOOL transient = FALSE;
    std::wstring domain;
    if (FAILED(cookie->get_IsSession(&transient))) return false;
    if (!transient) continue;
    if (!ReadString(cookie.Get(), &ICoreWebView2Cookie::get_Domain, domain) ||
        !ReadString(cookie.Get(), &ICoreWebView2Cookie::get_Path, item.path)) return false;
    item.site = site;
    item.explicit_domain = !domain.empty() && domain.front() == L'.';
    if (domain != item.Domain()) continue;
    item.saved = std::time(nullptr);
    if (FAILED(cookie->get_IsSecure(&item.secure)) ||
        FAILED(cookie->get_IsHttpOnly(&item.http_only)) ||
        FAILED(cookie->get_SameSite(&item.same_site))) return false;
    if (!Allowed(site, item.name, item.path, item.http_only != 0,
                 item.secure != 0, item.explicit_domain)) continue;
    if (!ReadString(cookie.Get(), &ICoreWebView2Cookie::get_Value, item.value)) return false;
    if (item.Valid()) records.push_back(item);
  }
  return true;
}

#ifdef _DEBUG
// Only the no-network, synthetic profile uses these hard-coded records.
const Entry fixtures[] = {
    {0, 0, L"TGC", L"/authserver", L"example-sso", TRUE, TRUE, COREWEBVIEW2_COOKIE_SAME_SITE_KIND_STRICT},
    {1, 0, L"JSESSIONID", L"/dtjwapp", L"example-jw", TRUE, TRUE, COREWEBVIEW2_COOKIE_SAME_SITE_KIND_NONE},
    {1, 0, L"_WEU", L"/", L"example-weu"},
    {2, 0, L"SESSION", L"/", L"example-lms", TRUE, TRUE},
    {2, 0, L"SESSIONID", L"/", L"example-older", TRUE, TRUE},
    {0, 0, L"__Host-session", L"/", L"example-host", TRUE, TRUE},
    {2, 0, L"__Secure-_lms_session", L"/", L"example-domain", TRUE, TRUE,
     COREWEBVIEW2_COOKIE_SAME_SITE_KIND_LAX, true},
};
const Entry newer{2, 0, L"SESSIONID", L"/", L"example-current", TRUE, TRUE};

bool VerifyFixture(const std::vector<Entry>& records) {
  if (records.size() != std::size(fixtures)) return false;
  for (const auto& fixture : fixtures) {
    const auto& expected = fixture.name == newer.name ? newer : fixture;
    if (std::none_of(records.begin(), records.end(), [&](const Entry& e) {
          return expected.site == e.site && expected.name == e.name &&
                 expected.path == e.path && expected.value == e.value &&
                 expected.secure == e.secure && expected.http_only == e.http_only &&
                 expected.explicit_domain == e.explicit_domain &&
                 expected.same_site == e.same_site;
        })) return false;
  }
  return true;
}
#endif

class SessionTask : public std::enable_shared_from_this<SessionTask> {
 public:
  SessionTask(CampusStore& store, SessionAction action,
              std::function<bool()> current, std::function<void(const char*)> done)
      : store_(store), action_(action), current_(std::move(current)),
        done_(std::move(done)) {}

  void Start(ICoreWebView2_18* view) {
    if (!view || FAILED(view->get_CookieManager(&manager_)) || !manager_) {
      return done_("unavailable");
    }
#ifdef _DEBUG
    if (action_ == SessionAction::verifyFixture) {
      if (!store_.SyntheticSession()) return done_("unavailable");
      return Next();
    }
#endif
#ifdef _DEBUG
    if (action_ == SessionAction::restore && store_.SyntheticSession() &&
        !newer.Install(manager_.Get())) return done_("unavailable");
#endif
    std::optional<std::string> bytes;
    if (!store_.ReadSessions(bytes)) return done_("unavailable");
    if (bytes) {
      const bool valid = Decode(*bytes, records_, changed_);
      SecureZeroMemory(bytes->data(), bytes->size());
      if (!valid) return done_("unavailable");
    }
    if (action_ != SessionAction::restore) {
      // Only replace SSO and the just-synced site. The other site's
      // independent last-success timestamp never moves forward here.
      records_.erase(std::remove_if(records_.begin(), records_.end(),
                                    [&](const Entry& e) { return Selected(e.site); }),
                     records_.end());
      changed_ = true;
    }
    Next();
  }

 private:
  CampusStore& store_;
  SessionAction action_;
  std::function<bool()> current_;
  std::function<void(const char*)> done_;
  ComPtr<Manager> manager_;
  std::vector<Entry> records_;
  uint32_t site_ = 0;
  bool changed_ = false, any_ = false;

  bool Selected(uint32_t index) const {
    if (!index || action_ == SessionAction::restore) return true;
#ifdef _DEBUG
    if (action_ == SessionAction::verifyFixture) return true;
#endif
    return index < std::size(kSites) && kSites[index].action == action_;
  }

  void Next() {
    if (!current_()) return;
    while (site_ < std::size(kSites) && !Selected(site_)) ++site_;
    if (site_ == std::size(kSites)) {
#ifdef _DEBUG
      if (action_ == SessionAction::verifyFixture) {
        return done_(VerifyFixture(records_) ? "verified" : "unavailable");
      }
#endif
      if (changed_ && !Persist(store_, records_)) return done_("unavailable");
      if (!any_) return done_("empty");
      return done_(action_ == SessionAction::restore ? "restored" : "saved");
    }
    auto callback = Callback<ICoreWebView2GetCookiesCompletedHandler>(
        [self = shared_from_this()](HRESULT status, ICoreWebView2CookieList* list) -> HRESULT {
          if (!self->current_()) return S_OK;
          try {
            if (FAILED(status) || !self->Visit(list)) {
              self->done_("unavailable");
            } else {
              ++self->site_;
              self->Next();
            }
          } catch (...) {
            self->done_("unavailable");
          }
          return S_OK;
        });
    if (FAILED(manager_->GetCookies(kSites[site_].Url().c_str(), callback.Get()))) {
      done_("unavailable");
    }
  }

  bool Visit(ICoreWebView2CookieList* list) {
    const bool restoring = action_ == SessionAction::restore;
    const auto before = records_.size();
    std::set<std::wstring> occupied;
    if (!Collect(list, site_, restoring, records_, occupied)) return false;
#ifdef _DEBUG
    if (action_ == SessionAction::verifyFixture) {
      UINT32 count = 0;
      if (FAILED(list->get_Count(&count)) || count != records_.size() - before) {
        return false;
      }
    }
#endif
    if (!restoring) {
      any_ |= records_.size() > before;
      return true;
    }
    for (auto it = records_.begin(); it != records_.end();) {
      if (it->site != site_) {
        ++it;
      } else if (occupied.count(it->name)) {
        // Avoid ever replaying a shadowed old record on a later startup.
        it = records_.erase(it);
        changed_ = true;
      } else {
        if (!current_() || !it->Install(manager_.Get())) return false;
        any_ = true;
        ++it;
      }
    }
    return true;
  }
};
}  // namespace

void StartCampusSession(ICoreWebView2_18* view, CampusStore& store,
                        SessionAction action, std::function<bool()> current,
                        std::function<void(const char*)> done) {
  auto task = std::make_shared<SessionTask>(store, action, std::move(current),
                                            std::move(done));
  task->Start(view);
}

#ifdef _DEBUG
bool InstallSessionFixture(ICoreWebView2_18* view, CampusStore& store, bool seed) {
  ComPtr<Manager> manager;
  if (!store.SyntheticSession() || !view ||
      FAILED(view->get_CookieManager(&manager))) return false;
  if (!seed) {
    std::optional<std::string> bytes;
    std::vector<Entry> saved, expired;
    bool pruned = false;
    if (!store.ReadSessions(bytes) || !bytes ||
        !Decode(*bytes, saved, pruned) || pruned ||
        saved.size() != std::size(fixtures)) return false;
    int64_t newest = 0;
    for (const auto& entry : saved) newest = (std::max)(newest, entry.saved);
    if (!Decode(*bytes, expired, pruned, newest + kLifetime) ||
        !expired.empty() || !pruned) return false;
    SecureZeroMemory(bytes->data(), bytes->size());
  }
  for (const auto& item : fixtures) {
    if (seed) {
      if (!item.Install(manager.Get())) return false;
    } else if (FAILED(manager->DeleteCookiesWithDomainAndPath(
                   item.name.c_str(), item.Domain().c_str(), item.path.c_str()))) {
      return false;
    }
  }
  // These must not enter the native file, even when marked HttpOnly.
  for (auto name : {L"password_session", L"ticket_session", L"route_session",
                    L"QR_session", L"analytics_session", L"SESSION_ID"}) {
    if (!seed) {
      if (FAILED(manager->DeleteCookiesWithDomainAndPath(
              name, kSites[1].host, L"/"))) return false;
      continue;
    }
    ComPtr<ICoreWebView2Cookie> cookie;
    if (FAILED(manager->CreateCookie(name, L"example-excluded", kSites[1].host,
                                     L"/", &cookie)) ||
        FAILED(cookie->put_IsSecure(TRUE)) || FAILED(cookie->put_IsHttpOnly(TRUE)) ||
        (wcscmp(name, L"SESSION_ID") == 0 &&
         FAILED(cookie->put_Expires(static_cast<double>(std::time(nullptr)) + 7200))) ||
        FAILED(manager->AddOrUpdateCookie(cookie.Get()))) return false;
  }
  return true;
}
#endif
