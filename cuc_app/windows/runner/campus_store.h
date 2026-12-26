#ifndef RUNNER_CAMPUS_STORE_H_
#define RUNNER_CAMPUS_STORE_H_

#include <windows.h>

#include <optional>
#include <string>

// This profile is exclusive to one running process. No session values are
// imported from or exported to the user's regular browser.
class CampusStore {
 public:
  CampusStore() = default;
  CampusStore(const CampusStore&) = delete;
  CampusStore& operator=(const CampusStore&) = delete;
  ~CampusStore();

  bool Open();
  bool Read(std::optional<std::string>& value);
  bool Write(const std::string& value);
  bool ReadSessions(std::optional<std::string>& value);
  bool WriteSessions(const std::string& value);
  bool BeginClear();
  bool EndClear();
  bool NeedsClear() const;

  std::wstring WebData() const { return folder_ + L"\\WebView"; }
#ifdef _DEBUG
  bool SyntheticSession() const { return session_test_; }
#endif

 private:
#ifdef _DEBUG
  bool session_test_ = false;
#endif
  std::wstring folder_;
  HANDLE lock_ = INVALID_HANDLE_VALUE;
};

#endif  // RUNNER_CAMPUS_STORE_H_
