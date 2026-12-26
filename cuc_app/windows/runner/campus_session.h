#ifndef RUNNER_CAMPUS_SESSION_H_
#define RUNNER_CAMPUS_SESSION_H_

#include <functional>
#include <string>

#include "campus_sites.g.h"

class CampusStore;
struct ICoreWebView2_18;

// Called on the WebView STA. All callbacks stay on it. If the controller is
// closed, the owner cancels the result and invalidates the lifetime check.
void StartCampusSession(ICoreWebView2_18* view, CampusStore& store,
                        SessionAction action, std::function<bool()> current,
                        std::function<void(const char*)> done);

#ifdef _DEBUG
bool InstallSessionFixture(ICoreWebView2_18* view, CampusStore& store, bool seed);
#endif

#endif  // RUNNER_CAMPUS_SESSION_H_
