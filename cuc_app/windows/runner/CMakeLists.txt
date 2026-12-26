cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "campus_bridge.cpp"
  "campus_store.cpp"
  "campus_session.cpp"
  "flutter_window.cpp"
  "main.cpp"
  "utils.cpp"
  "win32_window.cpp"
  "${FLUTTER_MANAGED_DIR}/generated_plugin_registrant.cc"
  "Runner.rc"
  "runner.exe.manifest"
)

# Apply the standard set of build settings. This can be removed for applications
# that need different build settings.
apply_standard_settings(${BINARY_NAME})

# Add preprocessor definitions for the build version.
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION=\"${FLUTTER_VERSION}\"")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MAJOR=${FLUTTER_VERSION_MAJOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_MINOR=${FLUTTER_VERSION_MINOR}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_PATCH=${FLUTTER_VERSION_PATCH}")
target_compile_definitions(${BINARY_NAME} PRIVATE "FLUTTER_VERSION_BUILD=${FLUTTER_VERSION_BUILD}")

# Disable Windows macros that collide with C++ standard library functions.
target_compile_definitions(${BINARY_NAME} PRIVATE "NOMINMAX")

# Add dependency libraries and include directories. Add any application-specific
# dependencies here.
target_link_libraries(${BINARY_NAME} PRIVATE flutter flutter_wrapper_app)
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib" "ole32.lib" "uuid.lib" "comctl32.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# A pinned, local NuGet package keeps clean builds reproducible when offline.
set(webview_archive "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/microsoft.web.webview2.1.0.2903.40.nupkg")
set(webview_dir "${CMAKE_CURRENT_BINARY_DIR}/webview2-1.0.2903.40")
file(SHA256 "${webview_archive}" webview_hash)
if(NOT webview_hash STREQUAL "ef128016dd1e51c59178c827ed5b8aa3322c57afa8675d930f8109505542ad74")
  message(FATAL_ERROR "Unexpected WebView2 SDK archive. See windows/third_party/README.md.")
endif()
if(CMAKE_GENERATOR_PLATFORM MATCHES "^[Aa][Rr][Mm]64$")
  set(webview_arch arm64)
else()
  set(webview_arch x64)
endif()
file(MAKE_DIRECTORY "${webview_dir}")
execute_process(
  COMMAND "${CMAKE_COMMAND}" -E tar xf "${webview_archive}"
          "build/native/include/WebView2.h"
          "build/native/${webview_arch}/WebView2LoaderStatic.lib"
          "LICENSE.txt" "NOTICE.txt"
  WORKING_DIRECTORY "${webview_dir}" RESULT_VARIABLE webview_result)
if(NOT webview_result EQUAL 0)
  message(FATAL_ERROR "Cannot extract the Windows WebView2 SDK.")
endif()
target_include_directories(${BINARY_NAME} SYSTEM PRIVATE "${webview_dir}/build/native/include")
target_link_libraries(${BINARY_NAME} PRIVATE
  "${webview_dir}/build/native/${webview_arch}/WebView2LoaderStatic.lib"
  crypt32.lib version.lib shlwapi.lib shell32.lib)
install(FILES "${webview_dir}/LICENSE.txt" "${webview_dir}/NOTICE.txt"
        DESTINATION "$<TARGET_FILE_DIR:${BINARY_NAME}>/data/licenses/webview2" COMPONENT Runtime)

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)
