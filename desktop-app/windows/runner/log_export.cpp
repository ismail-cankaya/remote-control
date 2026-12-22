#include "log_export.h"

#include <objbase.h>
#include <shellapi.h>

#include <vector>

const char* LogExportResultName(LogExportResult result) {
  switch (result) {
    case LogExportResult::kDone:
      return "done";
    case LogExportResult::kCancelled:
      return "cancelled";
    case LogExportResult::kUnavailable:
      return "unavailable";
    case LogExportResult::kFailed:
      break;
  }
  return "failed";
}

std::wstring QuoteArgument(const std::wstring& arg) {
  std::wstring out = L"\"";
  size_t slashes = 0;
  for (const wchar_t c : arg) {
    if (c == L'\\') {
      ++slashes;
      continue;
    }
    // Tırnaktan önceki ters bölüler ikiye katlanır; diğerleri olduğu gibi kalır.
    out.append(c == L'"' ? slashes * 2 + 1 : slashes, L'\\');
    slashes = 0;
    out.push_back(c);
  }
  out.append(slashes * 2, L'\\');
  out.push_back(L'"');
  return out;
}

std::wstring ServicePathFor(const std::wstring& app_exe) {
  const size_t file = app_exe.find_last_of(L'\\');
  if (file == std::wstring::npos || file == 0) return L"";
  const size_t dir = app_exe.find_last_of(L'\\', file - 1);
  if (dir == std::wstring::npos) return L"";
  const std::wstring name = app_exe.substr(dir + 1, file - dir - 1);
  if (::lstrcmpiW(name.c_str(), L"app") != 0) return L"";
  return app_exe.substr(0, dir + 1) + L"rc-service.exe";
}

std::wstring FindService() {
  std::vector<wchar_t> buffer(32768);
  const DWORD length = ::GetModuleFileNameW(
      nullptr, buffer.data(), static_cast<DWORD>(buffer.size()));
  if (length == 0 || length >= buffer.size()) return L"";
  const std::wstring path =
      ServicePathFor(std::wstring(buffer.data(), length));
  if (path.empty()) return L"";
  const DWORD attributes = ::GetFileAttributesW(path.c_str());
  if (attributes == INVALID_FILE_ATTRIBUTES ||
      (attributes & FILE_ATTRIBUTE_DIRECTORY) != 0) {
    return L"";
  }
  return path;
}

int RunServiceElevated(HWND owner, const std::wstring& service,
                       const std::wstring& parameters) {
  const HRESULT com = ::CoInitializeEx(
      nullptr, COINIT_APARTMENTTHREADED | COINIT_DISABLE_OLE1DDE);
  SHELLEXECUTEINFOW info = {};
  info.cbSize = sizeof(info);
  info.fMask = SEE_MASK_NOCLOSEPROCESS | SEE_MASK_NOASYNC | SEE_MASK_FLAG_NO_UI;
  info.hwnd = owner;
  info.lpVerb = L"runas";
  info.lpFile = service.c_str();
  info.lpParameters = parameters.c_str();
  info.nShow = SW_HIDE;
  int result = kElevationFailed;
  if (!::ShellExecuteExW(&info)) {
    if (::GetLastError() == ERROR_CANCELLED) result = kElevationCancelled;
  } else if (info.hProcess != nullptr) {
    DWORD code = 1;
    if (::WaitForSingleObject(info.hProcess, INFINITE) == WAIT_OBJECT_0 &&
        ::GetExitCodeProcess(info.hProcess, &code)) {
      result = static_cast<int>(code);
    }
    ::CloseHandle(info.hProcess);
  }
  if (SUCCEEDED(com)) ::CoUninitialize();
  return result;
}

LogExportResult RunLogExport(HWND owner, const std::wstring& service,
                             const std::wstring& target) {
  switch (RunServiceElevated(owner, service,
                             L"export-logs " + QuoteArgument(target))) {
    case 0:
      return LogExportResult::kDone;
    case kElevationCancelled:
      return LogExportResult::kCancelled;
  }
  return LogExportResult::kFailed;
}
