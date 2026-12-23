cmake_minimum_required(VERSION 3.14)
project(runner LANGUAGES CXX)

# Define the application target. To change its name, change BINARY_NAME in the
# top-level CMakeLists.txt, not the value here, or `flutter run` will no longer
# work.
#
# Any new source files that you add to the application should be added here.
add_executable(${BINARY_NAME} WIN32
  "bluetooth_tunnel.cpp"
  "clipboard.cpp"
  "flutter_window.cpp"
  "key_capture_logic.cpp"
  "keyboard_hook.cpp"
  "log_export.cpp"
  "main.cpp"
  "tray.cpp"
  "utils.cpp"
  "virtual_camera.cpp"
  "../virtual_camera/frame_share.cpp"
  "../virtual_camera/nv12_scale.cpp"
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
target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib" "ws2_32.lib" "bthprops.lib")
# Sanal kamera: telefonun görüntü izi flutter_webrtc eklentisinden alınır.
target_link_libraries(${BINARY_NAME} PRIVATE flutter_webrtc_plugin
  "mfplat.lib" "mfuuid.lib" "ole32.lib")
target_include_directories(${BINARY_NAME} PRIVATE "${CMAKE_SOURCE_DIR}")

# Run the Flutter tool portions of the build. This must not be removed.
add_dependencies(${BINARY_NAME} flutter_assemble)

# Klavye yakalama mantığının testi; yalnız istenince derlenir:
# cmake --build build/windows/x64 --config Release --target key_capture_logic_test
add_executable(key_capture_logic_test EXCLUDE_FROM_ALL
  "key_capture_logic.cpp"
  "keyboard_hook.cpp"
  "test/key_capture_logic_test.cpp"
)
apply_standard_settings(key_capture_logic_test)
target_compile_options(key_capture_logic_test PRIVATE /utf-8)
target_compile_definitions(key_capture_logic_test PRIVATE "NOMINMAX")

# Günlük dışa aktarmanın yol ve tırnaklama testleri; yalnız istenince derlenir:
# cmake --build build/windows/x64 --config Release --target log_export_test
add_executable(log_export_test EXCLUDE_FROM_ALL
  "log_export.cpp"
  "test/log_export_test.cpp"
)
apply_standard_settings(log_export_test)
target_compile_options(log_export_test PRIVATE /utf-8)
target_compile_definitions(log_export_test PRIVATE "NOMINMAX")

# Pano testleri; yalnız istenince derlenir (`canli` argümanı kullanıcının panosunu değiştirir):
# cmake --build build/windows/x64 --config Release --target clipboard_test
add_executable(clipboard_test EXCLUDE_FROM_ALL
  "clipboard.cpp"
  "test/clipboard_test.cpp"
)
apply_standard_settings(clipboard_test)
target_compile_options(clipboard_test PRIVATE /utf-8)
target_compile_definitions(clipboard_test PRIVATE "NOMINMAX")

# Bluetooth köprüsü testleri (radyo gerekmez); yalnız istenince derlenir:
# cmake --build build/windows/x64 --config Release --target bluetooth_tunnel_test
add_executable(bluetooth_tunnel_test EXCLUDE_FROM_ALL
  "bluetooth_tunnel.cpp"
  "test/bluetooth_tunnel_test.cpp"
)
apply_standard_settings(bluetooth_tunnel_test)
target_compile_options(bluetooth_tunnel_test PRIVATE /utf-8)
target_compile_definitions(bluetooth_tunnel_test PRIVATE "NOMINMAX")
target_link_libraries(bluetooth_tunnel_test PRIVATE "ws2_32.lib" "bthprops.lib")

# Bildirim alanı testleri; yalnız istenince derlenir (`canli` argümanı görev çubuğuna kısa süre
# simge ekler):
# cmake --build build/windows/x64 --config Release --target tray_test
add_executable(tray_test EXCLUDE_FROM_ALL
  "tray.cpp"
  "test/tray_test.cpp"
)
apply_standard_settings(tray_test)
target_compile_options(tray_test PRIVATE /utf-8)
target_compile_definitions(tray_test PRIVATE "NOMINMAX")
