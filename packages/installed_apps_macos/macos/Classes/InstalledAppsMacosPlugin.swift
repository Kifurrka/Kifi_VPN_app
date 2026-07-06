import Cocoa
import FlutterMacOS

public class InstalledAppsMacosPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.vpnapp/installed_apps",
      binaryMessenger: registrar.messenger
    )
    let instance = InstalledAppsMacosPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "getInstalledApps":
      result(getInstalledApps())
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func getInstalledApps() -> [[String: String]] {
    var apps: [[String: String]] = []
    var seen = Set<String>()
    let directories = [
      "/Applications",
      NSHomeDirectory() + "/Applications",
    ]

    for directory in directories {
      guard let contents = try? FileManager.default.contentsOfDirectory(atPath: directory) else {
        continue
      }

      for item in contents where item.hasSuffix(".app") {
        let appPath = (directory as NSString).appendingPathComponent(item)
        let plistPath = (appPath as NSString).appendingPathComponent("Contents/Info.plist")
        guard let plist = NSDictionary(contentsOfFile: plistPath) as? [String: Any] else {
          continue
        }

        let executable = plist["CFBundleExecutable"] as? String ?? ""
        let name = plist["CFBundleName"] as? String
          ?? plist["CFBundleDisplayName"] as? String
          ?? item.replacingOccurrences(of: ".app", with: "")

        if executable.isEmpty || seen.contains(executable) {
          continue
        }

        seen.insert(executable)
        apps.append([
          "packageName": executable,
          "appName": name,
        ])
      }
    }

    apps.sort { ($0["appName"] ?? "") < ($1["appName"] ?? "") }
    return apps
  }
}
