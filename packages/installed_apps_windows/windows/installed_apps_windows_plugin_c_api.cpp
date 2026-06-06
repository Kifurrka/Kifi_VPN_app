#include "include/installed_apps_windows/installed_apps_windows_plugin_c_api.h"

#include "installed_apps_windows_plugin.h"

void InstalledAppsWindowsPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  InstalledAppsWindowsPluginRegisterWithRegistrar(registrar);
}
