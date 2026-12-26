#include "campus_store.h"

#include <dpapi.h>
#include <shlobj.h>

#include <memory>
#include <vector>

namespace {
constexpr DWORD kCacheLimit = 32 * 1024 * 1024;
constexpr wchar_t kFile[] = L"\\sync.data";
constexpr wchar_t kTemp[] = L"\\sync.tmp";
constexpr wchar_t kClear[] = L"\\clear.pending";
constexpr wchar_t kSessions[] = L"\\campus-session.data";
constexpr wchar_t kSessionTemp[] = L"\\campus-session.tmp";
constexpr DWORD kSessionLimit = 256 * 1024;
// Domain separation prevents a swapped session file being decoded as sync data.
BYTE purpose[] = "CUC Helper/native session/v1";
DATA_BLOB session_purpose{sizeof(purpose), purpose};

bool RemoveIfPresent(const std::wstring& path) {
  return DeleteFileW(path.c_str()) || GetLastError() == ERROR_FILE_NOT_FOUND;
}

bool WriteBytes(const std::wstring& path, const DATA_BLOB& bytes) {
  HANDLE file = CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr,
                            CREATE_ALWAYS, FILE_FLAG_WRITE_THROUGH, nullptr);
  if (file == INVALID_HANDLE_VALUE) return false;
  DWORD written = 0;
  bool ok = (!bytes.cbData ||
             (WriteFile(file, bytes.pbData, bytes.cbData, &written, nullptr) &&
              written == bytes.cbData)) &&
            FlushFileBuffers(file);
  CloseHandle(file);
  return ok;
}
}  // namespace

CampusStore::~CampusStore() {
  if (lock_ != INVALID_HANDLE_VALUE) CloseHandle(lock_);
}

bool CampusStore::Open() {
  if (lock_ != INVALID_HANDLE_VALUE) return true;
  PWSTR base = nullptr;
  if (FAILED(SHGetKnownFolderPath(FOLDERID_LocalAppData, 0, nullptr, &base))) {
    return false;
  }
  folder_ = base;
  CoTaskMemFree(base);
#ifdef _DEBUG
  wchar_t test[2]{};
  session_test_ = GetEnvironmentVariableW(L"CUC_SESSION_SMOKE", test, 2) == 1 &&
                  test[0] == L'1';
  if (session_test_) {
    folder_ += L"\\CUC-Helper\\DebugSessionSmoke";
  } else {
    folder_ += GetEnvironmentVariableW(L"CUC_BRIDGE_SMOKE", test, 2) == 1 &&
                       test[0] == L'1'
                   ? L"\\CUC-Helper\\DebugSmoke"
                   : L"\\CUC-Helper\\DebugCampus";
  }
#else
  folder_ += L"\\CUC-Helper\\Campus";
#endif
  const int status = SHCreateDirectoryExW(nullptr, folder_.c_str(), nullptr);
  if (status != ERROR_SUCCESS && status != ERROR_ALREADY_EXISTS) return false;
  lock_ = CreateFileW((folder_ + L"\\profile.lock").c_str(), GENERIC_WRITE, 0,
                      nullptr, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  return lock_ != INVALID_HANDLE_VALUE;
}

namespace {
bool ReadProtected(const std::wstring& path, DWORD limit, DATA_BLOB* purpose_arg,
                   std::optional<std::string>& value) {
  value.reset();
  HANDLE file = CreateFileW(path.c_str(), GENERIC_READ, 0, nullptr,
                            OPEN_EXISTING, FILE_FLAG_OPEN_REPARSE_POINT, nullptr);
  if (file == INVALID_HANDLE_VALUE) return GetLastError() == ERROR_FILE_NOT_FOUND;
  std::unique_ptr<void, decltype(&CloseHandle)> handle(file, CloseHandle);
  LARGE_INTEGER length{};
  if (!GetFileSizeEx(file, &length) || length.QuadPart <= 0 ||
      length.QuadPart > limit + 65536) return false;
  const auto size = static_cast<DWORD>(length.QuadPart);
  std::vector<BYTE> bytes(size);
  DWORD read = 0;
  if (!ReadFile(file, bytes.data(), size, &read, nullptr) || read != size) {
    return false;
  }
  DATA_BLOB cipher{size, bytes.data()}, plain{};
  if (!CryptUnprotectData(&cipher, nullptr, purpose_arg, nullptr, nullptr,
                          CRYPTPROTECT_UI_FORBIDDEN, &plain)) {
    return false;
  }
  value.emplace(reinterpret_cast<const char*>(plain.pbData), plain.cbData);
  SecureZeroMemory(plain.pbData, plain.cbData);
  LocalFree(plain.pbData);
  return true;
}

bool WriteProtected(const std::wstring& path, const std::wstring& temp,
                    DWORD limit, DATA_BLOB* purpose_arg, const std::string& value) {
  if (value.empty() || value.size() > limit) return false;
  DATA_BLOB plain{static_cast<DWORD>(value.size()),
                  reinterpret_cast<BYTE*>(const_cast<char*>(value.data()))};
  DATA_BLOB cipher{};
  if (!CryptProtectData(&plain, nullptr, purpose_arg, nullptr, nullptr,
                        CRYPTPROTECT_UI_FORBIDDEN, &cipher)) return false;
  const bool written = WriteBytes(temp, cipher);
  LocalFree(cipher.pbData);
  if (written && MoveFileExW(temp.c_str(), path.c_str(),
                             MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH)) {
    return true;
  }
  RemoveIfPresent(temp);
  return false;
}
}  // namespace

bool CampusStore::Read(std::optional<std::string>& value) {
  return ReadProtected(folder_ + kFile, kCacheLimit, nullptr, value);
}

bool CampusStore::Write(const std::string& value) {
  return WriteProtected(folder_ + kFile, folder_ + kTemp, kCacheLimit, nullptr, value);
}

bool CampusStore::ReadSessions(std::optional<std::string>& value) {
  return !NeedsClear() && ReadProtected(folder_ + kSessions, kSessionLimit,
                                        &session_purpose, value);
}

bool CampusStore::WriteSessions(const std::string& value) {
  if (NeedsClear()) return false;
  if (value.empty()) return RemoveIfPresent(folder_ + kSessions);
  return WriteProtected(folder_ + kSessions, folder_ + kSessionTemp,
                        kSessionLimit, &session_purpose, value);
}

// A crash half-way through sign-out must not restore any previous account.
bool CampusStore::NeedsClear() const {
  auto attrs = GetFileAttributesW((folder_ + kClear).c_str());
  return attrs != INVALID_FILE_ATTRIBUTES || GetLastError() != ERROR_FILE_NOT_FOUND;
}

bool CampusStore::BeginClear() {
  return WriteBytes(folder_ + kClear, {}) &&
         RemoveIfPresent(folder_ + kSessionTemp) && RemoveIfPresent(folder_ + kSessions) &&
         RemoveIfPresent(folder_ + kTemp) && RemoveIfPresent(folder_ + kFile);
}

bool CampusStore::EndClear() {
  return RemoveIfPresent(folder_ + kClear);
}
