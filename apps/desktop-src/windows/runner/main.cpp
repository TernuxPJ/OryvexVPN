#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>
#include <cwchar>
#include <shellapi.h>

#include "flutter_window.h"
#include "utils.h"
#include "tray_popup.h"

namespace {

// Every child the app starts (the core, Tor's transports) joins this job, and the job
// kills them all when the last handle to it closes: the app exiting, or crashing, takes the
// core with it. A proxy backup is restored synchronously on normal disconnect/quit and retried
// from disk on the next launch after a crash. Failure is harmless (an outer job without
// breakaway on old Windows).
bool IsProcessElevated() {
  BOOL elevated = FALSE;
  HANDLE token = nullptr;
  if (::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    TOKEN_ELEVATION elevation = {};
    DWORD size = sizeof(TOKEN_ELEVATION);
    if (::GetTokenInformation(token, TokenElevation, &elevation, sizeof(elevation), &size)) {
      elevated = elevation.TokenIsElevated != 0;
    }
    ::CloseHandle(token);
  }
  return elevated != FALSE;
}

bool RelaunchAsAdministrator(const wchar_t* command_line) {
  wchar_t exe_path[MAX_PATH] = {};
  if (::GetModuleFileNameW(nullptr, exe_path, MAX_PATH) == 0) {
    return false;
  }
  HINSTANCE res = ::ShellExecuteW(
      nullptr,
      L"runas",
      exe_path,
      (command_line != nullptr && command_line[0] != L'\0') ? command_line : nullptr,
      nullptr,
      SW_SHOWNORMAL);
  return reinterpret_cast<INT_PTR>(res) > 32;
}

void EnableWindowsDarkMenus() {
  // Enable dark mode for native Win32 system tray context menus on Windows 10 1903+ / Windows 11.
  HMODULE uxtheme = ::LoadLibraryExW(L"uxtheme.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
  if (uxtheme == nullptr) return;
  using SetPreferredAppModeFn = int(WINAPI*)(int);
  using FlushMenuThemesFn = void(WINAPI*)();
  auto set_mode = reinterpret_cast<SetPreferredAppModeFn>(
      ::GetProcAddress(uxtheme, MAKEINTRESOURCEA(135)));
  auto flush_menus = reinterpret_cast<FlushMenuThemesFn>(
      ::GetProcAddress(uxtheme, MAKEINTRESOURCEA(136)));
  if (set_mode != nullptr) {
    set_mode(2);  // ForceDark
  }
  if (flush_menus != nullptr) {
    flush_menus();
  }
}

void JoinKillOnCloseJob() {
  HANDLE job = ::CreateJobObjectW(nullptr, nullptr);
  if (job == nullptr) {
    return;
  }
  JOBOBJECT_EXTENDED_LIMIT_INFORMATION info = {};
  info.BasicLimitInformation.LimitFlags =
      JOB_OBJECT_LIMIT_KILL_ON_JOB_CLOSE | JOB_OBJECT_LIMIT_BREAKAWAY_OK;
  if (!::SetInformationJobObject(job, JobObjectExtendedLimitInformation, &info,
                                 sizeof(info)) ||
      !::AssignProcessToJobObject(job, ::GetCurrentProcess())) {
    ::CloseHandle(job);
  }
  // On success the handle is deliberately kept open for the life of the process.
}

}  // namespace

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // Request Administrator elevation on interactive launches so Direct/DNS adapter changes
  // work cleanly without permission errors, but skip forced UAC when launched with --background
  // at Windows sign-in (HKCU\...\Run blocks or stalls elevated apps on logon).
  const bool is_background_launch =
      (command_line != nullptr) &&
      (wcsstr(command_line, L"--background") != nullptr ||
       wcsstr(command_line, L"--BACKGROUND") != nullptr);
  if (!is_background_launch && !IsProcessElevated()) {
    if (RelaunchAsAdministrator(command_line)) {
      return EXIT_SUCCESS;
    }
  }

  // One OryvexVPN at a time: a second one would fight over the proxy ports.
  const bool is_relaunch_elevated =
      (command_line != nullptr) &&
      (wcsstr(command_line, L"--relaunch-elevated") != nullptr);
  HANDLE single = ::CreateMutexW(nullptr, TRUE, L"Local\\OryvexVPN.SingleInstance");
  if (is_relaunch_elevated && single != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    for (int attempt = 0; attempt < 30; ++attempt) {
      ::CloseHandle(single);
      ::Sleep(100);
      single = ::CreateMutexW(nullptr, TRUE, L"Local\\OryvexVPN.SingleInstance");
      if (single != nullptr && ::GetLastError() != ERROR_ALREADY_EXISTS) {
        break;
      }
    }
  }
  if (single != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"OryvexVPN");
    if (existing != nullptr) {
      ::ShowWindow(existing, SW_SHOW);
      ::ShowWindow(existing, SW_RESTORE);
      ::SetForegroundWindow(existing);
    }
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  JoinKillOnCloseJob();
  EnableWindowsDarkMenus();

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments = GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  Win32Window::Point origin(80, 40);
  Win32Window::Size size(480, 860);
  if (!window.Create(L"OryvexVPN", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  // Failsafe: always clear stuck local Windows system proxy on app exit even if
  // the Dart isolate terminated before async dispose completed.
  {
    HKEY hKey = nullptr;
    if (::RegOpenKeyExW(
            HKEY_CURRENT_USER,
            L"Software\\Microsoft\\Windows\\CurrentVersion\\Internet Settings",
            0, KEY_QUERY_VALUE | KEY_SET_VALUE, &hKey) == ERROR_SUCCESS) {
      DWORD enable = 0;
      DWORD dwSize = sizeof(enable);
      DWORD dwType = 0;
      if (::RegQueryValueExW(hKey, L"ProxyEnable", nullptr, &dwType,
                             reinterpret_cast<LPBYTE>(&enable), &dwSize) == ERROR_SUCCESS &&
          enable == 1) {
        wchar_t srv[512] = {};
        DWORD srvBytes = sizeof(srv);
        bool isLocal = true;
        if (::RegQueryValueExW(hKey, L"ProxyServer", nullptr, &dwType,
                               reinterpret_cast<LPBYTE>(srv), &srvBytes) == ERROR_SUCCESS &&
            dwType == REG_SZ) {
          std::wstring s(srv);
          isLocal = (s.find(L"127.0.0.1") != std::wstring::npos ||
                     s.find(L"localhost") != std::wstring::npos);
        }
        if (isLocal) {
          DWORD zero = 0;
          ::RegSetValueExW(hKey, L"ProxyEnable", 0, REG_DWORD,
                           reinterpret_cast<const BYTE*>(&zero), sizeof(zero));
          ::RegDeleteValueW(hKey, L"ProxyServer");
          ::RegDeleteValueW(hKey, L"ProxyOverride");
          if (HMODULE hWinInet = ::LoadLibraryW(L"wininet.dll")) {
            using InternetSetOptionWFn = BOOL(WINAPI*)(void*, DWORD, void*, DWORD);
            auto fn = reinterpret_cast<InternetSetOptionWFn>(
                ::GetProcAddress(hWinInet, "InternetSetOptionW"));
            if (fn != nullptr) {
              fn(nullptr, 39 /* INTERNET_OPTION_SETTINGS_CHANGED */, nullptr, 0);
              fn(nullptr, 37 /* INTERNET_OPTION_REFRESH */, nullptr, 0);
            }
            ::FreeLibrary(hWinInet);
          }
        }
      }
      ::RegCloseKey(hKey);
    }
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
