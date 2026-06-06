#include "installed_apps_windows_plugin.h"

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>

#include <memory>
#include <set>
#include <string>
#include <vector>
#include <algorithm>

#include <windows.h>
#include <shlobj.h>

namespace {

std::wstring ReadRegString(HKEY root, const std::wstring& subkey, const std::wstring& value) {
  HKEY key = nullptr;
  if (RegOpenKeyExW(root, subkey.c_str(), 0, KEY_READ, &key) != ERROR_SUCCESS) {
    return L"";
  }

  DWORD type = 0;
  DWORD size = 0;
  if (RegQueryValueExW(key, value.c_str(), nullptr, &type, nullptr, &size) != ERROR_SUCCESS ||
      type != REG_SZ) {
    RegCloseKey(key);
    return L"";
  }

  std::vector<wchar_t> buffer(size / sizeof(wchar_t));
  if (RegQueryValueExW(key, value.c_str(), nullptr, &type,
                       reinterpret_cast<LPBYTE>(buffer.data()), &size) != ERROR_SUCCESS) {
    RegCloseKey(key);
    return L"";
  }
  RegCloseKey(key);
  return std::wstring(buffer.data());
}

std::wstring ExtractExeName(const std::wstring& display_icon) {
  if (display_icon.empty()) return L"";
  auto value = display_icon;
  if (value.front() == L'"') {
    const auto end = value.find(L'"', 1);
    if (end != std::wstring::npos) {
      value = value.substr(1, end - 1);
    }
  } else {
    const auto comma = value.find(L',');
    if (comma != std::wstring::npos) {
      value = value.substr(0, comma);
    }
  }

  const auto slash = value.find_last_of(L"\\/");
  const auto name = slash == std::wstring::npos ? value : value.substr(slash + 1);
  if (name.size() < 5) return L"";
  return name;
}

std::string WideToUtf8(const std::wstring& input) {
  if (input.empty()) return {};
  const int size = WideCharToMultiByte(CP_UTF8, 0, input.c_str(), -1, nullptr, 0, nullptr, nullptr);
  if (size <= 0) return {};
  std::string output(size - 1, '\0');
  WideCharToMultiByte(CP_UTF8, 0, input.c_str(), -1, output.data(), size, nullptr, nullptr);
  return output;
}

void CollectApps(HKEY root, flutter::EncodableList* apps, std::set<std::wstring>* seen) {
  const std::wstring uninstall_path =
      L"SOFTWARE\\Microsoft\\Windows\\CurrentVersion\\Uninstall";

  for (const auto* sub_root : {L"", L"SOFTWARE\\WOW6432Node\\"}) {
    HKEY key = nullptr;
    const std::wstring full_path = std::wstring(sub_root) + uninstall_path;
    if (RegOpenKeyExW(root, full_path.c_str(), 0, KEY_READ, &key) != ERROR_SUCCESS) {
      continue;
    }

    DWORD index = 0;
    wchar_t subkey_name[256];
    DWORD subkey_len = 256;
    while (RegEnumKeyExW(key, index++, subkey_name, &subkey_len, nullptr, nullptr, nullptr,
                         nullptr) == ERROR_SUCCESS) {
      const std::wstring subkey = full_path + L"\\" + subkey_name;
      const auto display_name = ReadRegString(root, subkey, L"DisplayName");
      const auto display_icon = ReadRegString(root, subkey, L"DisplayIcon");
      const auto exe_name = ExtractExeName(display_icon);

      if (display_name.empty() || exe_name.empty()) {
        subkey_len = 256;
        continue;
      }

      const auto key_id = display_name + L"|" + exe_name;
      if (!seen->insert(key_id).second) {
        subkey_len = 256;
        continue;
      }

      flutter::EncodableMap entry;
      entry[flutter::EncodableValue("appName")] = flutter::EncodableValue(WideToUtf8(display_name));
      entry[flutter::EncodableValue("packageName")] =
          flutter::EncodableValue(WideToUtf8(exe_name));
      apps->push_back(flutter::EncodableValue(entry));
      subkey_len = 256;
    }

    RegCloseKey(key);
  }
}

class InstalledAppsWindowsPlugin : public flutter::Plugin {
 public:
  static void RegisterWithRegistrar(flutter::PluginRegistrarWindows* registrar) {
    auto channel = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
        registrar->messenger(), "com.vpnapp/installed_apps",
        &flutter::StandardMethodCodec::GetInstance());

    auto plugin = std::make_unique<InstalledAppsWindowsPlugin>();
    channel->SetMethodCallHandler(
        [plugin_pointer = plugin.get()](const auto& call, auto result) {
          plugin_pointer->HandleMethodCall(call, std::move(result));
        });

    registrar->AddPlugin(std::move(plugin));
  }

  InstalledAppsWindowsPlugin() = default;

  virtual ~InstalledAppsWindowsPlugin() = default;

  InstalledAppsWindowsPlugin(const InstalledAppsWindowsPlugin&) = delete;
  InstalledAppsWindowsPlugin& operator=(const InstalledAppsWindowsPlugin&) = delete;

  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& method_call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
    if (method_call.method_name() != "getInstalledApps") {
      result->NotImplemented();
      return;
    }

    flutter::EncodableList apps;
    std::set<std::wstring> seen;
    CollectApps(HKEY_LOCAL_MACHINE, &apps, &seen);
    CollectApps(HKEY_CURRENT_USER, &apps, &seen);

    std::sort(apps.begin(), apps.end(), [](const auto& a, const auto& b) {
      const auto* am = std::get_if<flutter::EncodableMap>(&a);
      const auto* bm = std::get_if<flutter::EncodableMap>(&b);
      if (am == nullptr || bm == nullptr) return false;
      const auto an = am->find(flutter::EncodableValue("appName"));
      const auto bn = bm->find(flutter::EncodableValue("appName"));
      if (an == am->end() || bn == bm->end()) return false;
      const auto* as = std::get_if<std::string>(&an->second);
      const auto* bs = std::get_if<std::string>(&bn->second);
      if (as == nullptr || bs == nullptr) return false;
      return *as < *bs;
    });

    result->Success(flutter::EncodableValue(apps));
  }
};

}  // namespace

void InstalledAppsWindowsPluginRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  InstalledAppsWindowsPlugin::RegisterWithRegistrar(
      flutter::PluginRegistrarManager::GetInstance()
          ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar));
}
