#ifndef RUNNER_CAMPUS_BRIDGE_H_
#define RUNNER_CAMPUS_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <memory>

class CampusBridge;

std::shared_ptr<CampusBridge> RegisterCampusBridge(
    HWND owner, flutter::BinaryMessenger* messenger);

#endif  // RUNNER_CAMPUS_BRIDGE_H_
