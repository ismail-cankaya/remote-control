#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <algorithm>
#include <string>
#include <utility>

#include "flutter_window.h"
#include "tray.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();
  const auto has = [&command_line_arguments](const char* flag) {
    return std::find(command_line_arguments.begin(),
                     command_line_arguments.end(),
                     flag) != command_line_arguments.end();
  };
  // Mesaj bildiriminden açılış (rc-session): `--chat=<clientId>`.
  std::string chat;
  // Kabul edilen görüşmeden açılış (rc-session): `--call=<bilet>`.
  std::string call;
  constexpr char kChat[] = "--chat=";
  constexpr char kCall[] = "--call=";
  for (const std::string& arg : command_line_arguments) {
    if (arg.rfind(kChat, 0) == 0) chat = arg.substr(sizeof(kChat) - 1);
    if (arg.rfind(kCall, 0) == 0) call = arg.substr(sizeof(kCall) - 1);
  }
  // Zaten açıksa onun penceresi öne gelir; `--quit` (kaldırma programı) onu kapatır.
  if (!ClaimSingleInstance(has("--quit"), chat, call)) return EXIT_SUCCESS;
  const bool start_hidden = has("--hidden");

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project, start_hidden, std::move(chat),
                       std::move(call));
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1280, 720);
  if (!window.Create(L"Uzaktan Kontrol", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
