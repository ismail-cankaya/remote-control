cmake_minimum_required(VERSION 3.15)
project(virtual_camera LANGUAGES CXX)

# Windows'un kamera hizmeti (LocalService) yükler: Flutter'a ve VC++ çalışma zamanına bağlı
# değildir. Uygulamayla aynı klasöre kurulur; kaydını installer/remote-control.iss yazar.
# Üst proje eski ilkeyle açıldığından /MD bayrakları hazır gelir; burada kaldırılır.
foreach(flags CMAKE_CXX_FLAGS CMAKE_CXX_FLAGS_DEBUG CMAKE_CXX_FLAGS_PROFILE CMAKE_CXX_FLAGS_RELEASE)
  string(REGEX REPLACE "[/-]MDd?" "" ${flags} "${${flags}}")
endforeach()
function(camera_settings TARGET)
  target_compile_features(${TARGET} PRIVATE cxx_std_17)
  target_compile_options(${TARGET} PRIVATE /W4 /WX /utf-8 /EHsc)
  target_compile_definitions(${TARGET} PRIVATE
    NOMINMAX __WRL_CLASSIC_COM_STRICT__
    _WIN32_WINNT=0x0A00 NTDDI_VERSION=0x0A00000B)
  set_property(TARGET ${TARGET} PROPERTY
    MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
endfunction()

add_library(rc_camera SHARED
  "activate.cpp"
  "dll.cpp"
  "frame_share.cpp"
  "media_source.cpp"
  "nv12_scale.cpp"
  "rc_camera.def"
)
camera_settings(rc_camera)
target_link_libraries(rc_camera PRIVATE
  advapi32 ksuser mf mfplat mfsensorgroup mfuuid ole32 propsys runtimeobject shlwapi uuid)

# Kare aktarımı, ölçekleme ve kaynağın kendisi (kayıt gerekmez); yalnız istenince derlenir:
# cmake --build build/windows/x64 --config Release --target virtual_camera_test
add_executable(virtual_camera_test EXCLUDE_FROM_ALL
  "frame_share.cpp"
  "nv12_scale.cpp"
  "test/virtual_camera_test.cpp"
)
camera_settings(virtual_camera_test)
target_link_libraries(virtual_camera_test PRIVATE
  advapi32 mf mfplat mfreadwrite mfuuid ole32 propsys runtimeobject shlwapi uuid)
add_dependencies(virtual_camera_test rc_camera)
