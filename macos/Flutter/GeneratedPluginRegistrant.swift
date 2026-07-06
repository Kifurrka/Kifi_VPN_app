//
//  Generated file. Do not edit.
//

import FlutterMacOS
import Foundation

import app_links
import installed_apps_macos
import macos_desktop
import screen_retriever_macos
import shared_preferences_foundation
import tray_manager
import webview_flutter_wkwebview
import window_manager

func RegisterGeneratedPlugins(registry: FlutterPluginRegistry) {
  AppLinksMacosPlugin.register(with: registry.registrar(forPlugin: "AppLinksMacosPlugin"))
  InstalledAppsMacosPlugin.register(with: registry.registrar(forPlugin: "InstalledAppsMacosPlugin"))
  MacosDesktopPlugin.register(with: registry.registrar(forPlugin: "MacosDesktopPlugin"))
  ScreenRetrieverMacosPlugin.register(with: registry.registrar(forPlugin: "ScreenRetrieverMacosPlugin"))
  SharedPreferencesPlugin.register(with: registry.registrar(forPlugin: "SharedPreferencesPlugin"))
  TrayManagerPlugin.register(with: registry.registrar(forPlugin: "TrayManagerPlugin"))
  WebViewFlutterPlugin.register(with: registry.registrar(forPlugin: "WebViewFlutterPlugin"))
  WindowManagerPlugin.register(with: registry.registrar(forPlugin: "WindowManagerPlugin"))
}
