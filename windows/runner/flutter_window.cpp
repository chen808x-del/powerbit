#include "flutter_window.h"

#include <dpapi.h>
#include <commdlg.h>
#include <windows.h>

#include <cstdint>
#include <optional>
#include <string>
#include <vector>

#include "flutter/generated_plugin_registrant.h"

namespace {

std::wstring SecretFilePath() {
  const DWORD required =
      GetEnvironmentVariableW(L"LOCALAPPDATA", nullptr, 0);
  if (required == 0 || required > 32768) {
    return L"";
  }
  std::wstring local_app_data(required, L'\0');
  const DWORD written = GetEnvironmentVariableW(
      L"LOCALAPPDATA", local_app_data.data(), required);
  if (written == 0 || written >= required) {
    return L"";
  }
  local_app_data.resize(written);
  const std::wstring directory = local_app_data + L"\\PowerliftingTracker";
  CreateDirectoryW(directory.c_str(), nullptr);
  return directory + L"\\api_key.bin";
}

bool SaveSecret(const std::string& plaintext, std::string* error) {
  DATA_BLOB input;
  input.pbData = reinterpret_cast<BYTE*>(
      const_cast<char*>(plaintext.data()));
  input.cbData = static_cast<DWORD>(plaintext.size());
  DATA_BLOB encrypted;
  if (!CryptProtectData(&input, L"Powerlifting API Key", nullptr, nullptr,
                        nullptr, CRYPTPROTECT_UI_FORBIDDEN, &encrypted)) {
    *error = "Windows could not protect the API key.";
    return false;
  }
  const std::wstring path = SecretFilePath();
  if (path.empty()) {
    LocalFree(encrypted.pbData);
    *error = "LOCALAPPDATA is unavailable.";
    return false;
  }
  HANDLE file = CreateFileW(path.c_str(), GENERIC_WRITE, 0, nullptr,
                            CREATE_ALWAYS, FILE_ATTRIBUTE_HIDDEN, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    LocalFree(encrypted.pbData);
    *error = "Could not create the secure configuration file.";
    return false;
  }
  DWORD bytes_written = 0;
  const bool size_ok =
      WriteFile(file, &encrypted.cbData, sizeof(DWORD), &bytes_written,
                nullptr) &&
      bytes_written == sizeof(DWORD);
  const bool data_ok =
      size_ok &&
      WriteFile(file, encrypted.pbData, encrypted.cbData, &bytes_written,
                nullptr) &&
      bytes_written == encrypted.cbData;
  CloseHandle(file);
  LocalFree(encrypted.pbData);
  if (!data_ok) {
    *error = "Could not write the secure configuration file.";
  }
  return data_ok;
}

std::optional<std::string> LoadSecret(std::string* error) {
  const std::wstring path = SecretFilePath();
  if (path.empty()) {
    *error = "LOCALAPPDATA is unavailable.";
    return std::nullopt;
  }
  HANDLE file = CreateFileW(path.c_str(), GENERIC_READ, FILE_SHARE_READ,
                            nullptr, OPEN_EXISTING, FILE_ATTRIBUTE_NORMAL,
                            nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return std::nullopt;
  }
  DWORD size = 0;
  DWORD bytes_read = 0;
  if (!ReadFile(file, &size, sizeof(DWORD), &bytes_read, nullptr) ||
      bytes_read != sizeof(DWORD) || size == 0 || size > 1024 * 1024) {
    CloseHandle(file);
    *error = "The secure configuration file is invalid.";
    return std::nullopt;
  }
  std::vector<BYTE> encrypted_data(size);
  const bool read_ok =
      ReadFile(file, encrypted_data.data(), size, &bytes_read, nullptr) &&
      bytes_read == size;
  CloseHandle(file);
  if (!read_ok) {
    *error = "Could not read the secure configuration file.";
    return std::nullopt;
  }

  DATA_BLOB encrypted;
  encrypted.pbData = encrypted_data.data();
  encrypted.cbData = size;
  DATA_BLOB plaintext;
  if (!CryptUnprotectData(&encrypted, nullptr, nullptr, nullptr, nullptr,
                          CRYPTPROTECT_UI_FORBIDDEN, &plaintext)) {
    *error = "Windows could not unprotect the API key.";
    return std::nullopt;
  }
  std::string value(reinterpret_cast<char*>(plaintext.pbData),
                    plaintext.cbData);
  SecureZeroMemory(plaintext.pbData, plaintext.cbData);
  LocalFree(plaintext.pbData);
  return value;
}

bool ClearSecret() {
  const std::wstring path = SecretFilePath();
  if (path.empty()) {
    return false;
  }
  return DeleteFileW(path.c_str()) != 0 || GetLastError() == ERROR_FILE_NOT_FOUND;
}

std::string WideToUtf8(const wchar_t* value) {
  const int size = WideCharToMultiByte(CP_UTF8, 0, value, -1, nullptr, 0,
                                       nullptr, nullptr);
  if (size <= 0) {
    return "";
  }
  std::string result(size, '\0');
  WideCharToMultiByte(CP_UTF8, 0, value, -1, result.data(), size, nullptr,
                      nullptr);
  result.resize(size - 1);
  return result;
}

std::optional<std::string> PickImage(HWND owner) {
  wchar_t selected_path[MAX_PATH] = {};
  OPENFILENAMEW dialog = {};
  dialog.lStructSize = sizeof(dialog);
  dialog.hwndOwner = owner;
  dialog.lpstrFilter =
      L"Images\0*.png;*.jpg;*.jpeg;*.webp;*.gif\0All files\0*.*\0\0";
  dialog.lpstrFile = selected_path;
  dialog.nMaxFile = MAX_PATH;
  dialog.Flags =
      OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
  dialog.lpstrTitle = L"Select a template image";
  if (!GetOpenFileNameW(&dialog)) {
    return std::nullopt;
  }
  return WideToUtf8(selected_path);
}

std::vector<std::string> PickFiles(HWND owner, bool images_only) {
  std::vector<wchar_t> selected_paths(64 * 1024, L'\0');
  OPENFILENAMEW dialog = {};
  dialog.lStructSize = sizeof(dialog);
  dialog.hwndOwner = owner;
  dialog.lpstrFilter = images_only
      ? L"Images\0*.png;*.jpg;*.jpeg;*.webp;*.gif\0All files\0*.*\0\0"
      : L"Template files\0*.png;*.jpg;*.jpeg;*.webp;*.gif;*.pdf;*.txt;*.csv;*.xlsx;*.docx\0All files\0*.*\0\0";
  dialog.lpstrFile = selected_paths.data();
  dialog.nMaxFile = static_cast<DWORD>(selected_paths.size());
  dialog.Flags = OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR |
                 OFN_ALLOWMULTISELECT | OFN_EXPLORER;
  dialog.lpstrTitle =
      images_only ? L"Import template images" : L"Import template files";
  if (!GetOpenFileNameW(&dialog)) {
    return {};
  }

  const wchar_t* cursor = selected_paths.data();
  const std::wstring directory(cursor);
  cursor += directory.size() + 1;
  if (*cursor == L'\0') {
    return {WideToUtf8(directory.c_str())};
  }

  std::vector<std::string> paths;
  while (*cursor != L'\0') {
    const std::wstring filename(cursor);
    paths.push_back(WideToUtf8((directory + L"\\" + filename).c_str()));
    cursor += filename.size() + 1;
  }
  return paths;
}

std::optional<std::string> PickBackup(HWND owner) {
  wchar_t selected_path[MAX_PATH] = {};
  OPENFILENAMEW dialog = {};
  dialog.lStructSize = sizeof(dialog);
  dialog.hwndOwner = owner;
  dialog.lpstrFilter = L"Backup files\0*.zip\0All files\0*.*\0\0";
  dialog.lpstrFile = selected_path;
  dialog.nMaxFile = MAX_PATH;
  dialog.Flags =
      OFN_FILEMUSTEXIST | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
  dialog.lpstrTitle = L"Restore powerlifting backup";
  if (!GetOpenFileNameW(&dialog)) {
    return std::nullopt;
  }
  return WideToUtf8(selected_path);
}

std::optional<std::string> SaveBackup(
    HWND owner, const std::string& suggested_name,
    const std::vector<uint8_t>& bytes) {
  wchar_t selected_path[MAX_PATH] = {};
  const int suggested_size = MultiByteToWideChar(
      CP_UTF8, 0, suggested_name.c_str(), -1, nullptr, 0);
  if (suggested_size > 0 &&
      suggested_size <= static_cast<int>(std::size(selected_path))) {
    MultiByteToWideChar(CP_UTF8, 0, suggested_name.c_str(), -1,
                        selected_path, suggested_size);
  }
  OPENFILENAMEW dialog = {};
  dialog.lStructSize = sizeof(dialog);
  dialog.hwndOwner = owner;
  dialog.lpstrFilter = L"Backup files\0*.zip\0\0";
  dialog.lpstrFile = selected_path;
  dialog.nMaxFile = MAX_PATH;
  dialog.Flags = OFN_OVERWRITEPROMPT | OFN_PATHMUSTEXIST | OFN_NOCHANGEDIR;
  dialog.lpstrDefExt = L"zip";
  dialog.lpstrTitle = L"Export powerlifting backup";
  if (!GetSaveFileNameW(&dialog)) {
    return std::nullopt;
  }
  HANDLE file = CreateFileW(selected_path, GENERIC_WRITE, 0, nullptr,
                            CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) {
    return std::nullopt;
  }
  DWORD bytes_written = 0;
  const bool success =
      WriteFile(file, bytes.data(), static_cast<DWORD>(bytes.size()),
                &bytes_written, nullptr) &&
      bytes_written == bytes.size();
  CloseHandle(file);
  return success ? std::optional<std::string>(WideToUtf8(selected_path))
                 : std::nullopt;
}

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  secret_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.personal.powerlifting/secrets",
          &flutter::StandardMethodCodec::GetInstance());
  secret_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<
                 flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "saveApiKey") {
          const auto* value = std::get_if<std::string>(call.arguments());
          if (value == nullptr) {
            result->Error("secure_storage_error", "API key must be text.");
            return;
          }
          std::string error;
          if (SaveSecret(*value, &error)) {
            result->Success();
          } else {
            result->Error("secure_storage_error", error);
          }
        } else if (call.method_name() == "loadApiKey") {
          std::string error;
          const auto value = LoadSecret(&error);
          if (value.has_value()) {
            result->Success(flutter::EncodableValue(*value));
          } else if (error.empty()) {
            result->Success();
          } else {
            result->Error("secure_storage_error", error);
          }
        } else if (call.method_name() == "clearApiKey") {
          if (ClearSecret()) {
            result->Success();
          } else {
            result->Error("secure_storage_error",
                          "Could not clear the API key.");
          }
        } else {
          result->NotImplemented();
        }
      });
  file_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(),
          "com.personal.powerlifting/files",
          &flutter::StandardMethodCodec::GetInstance());
  file_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<
                 flutter::MethodResult<flutter::EncodableValue>> result) {
        if (call.method_name() == "pickImage") {
          const auto path = PickImage(GetHandle());
          if (path.has_value()) {
            result->Success(flutter::EncodableValue(*path));
          } else if (CommDlgExtendedError() == 0) {
            result->Success();
          } else {
            result->Error("file_picker_error",
                          "Windows could not open the image picker.");
          }
        } else if (call.method_name() == "pickImages" ||
                   call.method_name() == "pickFiles") {
          const bool images_only = call.method_name() == "pickImages";
          const auto paths = PickFiles(GetHandle(), images_only);
          if (CommDlgExtendedError() != 0) {
            result->Error("file_picker_error",
                          "Windows could not open the file picker.");
            return;
          }
          flutter::EncodableList encoded_paths;
          encoded_paths.reserve(paths.size());
          for (const auto& path : paths) {
            encoded_paths.emplace_back(path);
          }
          result->Success(flutter::EncodableValue(encoded_paths));
        } else if (call.method_name() == "pickBackup") {
          const auto path = PickBackup(GetHandle());
          if (path.has_value()) {
            result->Success(flutter::EncodableValue(*path));
          } else if (CommDlgExtendedError() == 0) {
            result->Success();
          } else {
            result->Error("file_picker_error",
                          "Windows could not open the backup picker.");
          }
        } else if (call.method_name() == "saveBackup") {
          const auto* arguments =
              std::get_if<flutter::EncodableMap>(call.arguments());
          if (arguments == nullptr) {
            result->Error("file_picker_error", "Invalid save arguments.");
            return;
          }
          const auto name_it =
              arguments->find(flutter::EncodableValue("fileName"));
          const auto bytes_it =
              arguments->find(flutter::EncodableValue("bytes"));
          if (name_it == arguments->end() || bytes_it == arguments->end()) {
            result->Error("file_picker_error", "Missing backup file data.");
            return;
          }
          const auto* name =
              std::get_if<std::string>(&name_it->second);
          const auto* bytes =
              std::get_if<std::vector<uint8_t>>(&bytes_it->second);
          if (name == nullptr || bytes == nullptr) {
            result->Error("file_picker_error", "Invalid backup file data.");
            return;
          }
          const auto path = SaveBackup(GetHandle(), *name, *bytes);
          if (path.has_value()) {
            result->Success(flutter::EncodableValue(*path));
          } else if (CommDlgExtendedError() == 0) {
            result->Success();
          } else {
            result->Error("file_picker_error",
                          "Windows could not save the backup.");
          }
        } else {
          result->NotImplemented();
        }
      });
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  file_channel_.reset();
  secret_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
