import Cocoa
import FlutterMacOS

public class MacosDesktopPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "com.vpnapp/macos_desktop",
      binaryMessenger: registrar.messenger
    )
    let instance = MacosDesktopPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "launchCoreHelper":
      launchCoreHelper(call, result: result)
    case "stopCoreHelper":
      stopCoreHelper(call, result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: - launchCoreHelper

  private func launchCoreHelper(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let baseDir = args["baseDir"] as? String,
          let workingDir = args["workingDir"] as? String,
          let tempDir = args["tempDir"] as? String else {
      result(FlutterError(code: "bad_args", message: "Missing core helper paths", details: nil))
      return
    }

    let debug = (args["debug"] as? Bool) ?? false
    guard let helperPath = resolveHelperPath() else {
      result(FlutterError(
        code: "missing_helper",
        message: "HiddifyCoreHelper not found in app bundle",
        details: nil
      ))
      return
    }

    let pidFile = "/tmp/kifi_helper.pid"
    let logFile = "/tmp/kifi_core_helper.log"

    // Build a shell command that:
    //   1. Kills any leftover HiddifyCoreHelper instances (by name and by PID
    //      file) so port 17078 is guaranteed to be free before we start.
    //   2. Launches the helper in the background.
    //   3. Writes its PID to /tmp/kifi_helper.pid for lifecycle management.
    let helperArgs = [
      shellQuote(baseDir),
      shellQuote(workingDir),
      shellQuote(tempDir),
      debug ? "1" : "0",
    ].joined(separator: " ")

    // Fallback cleanup: kill any surviving HiddifyCoreHelper process by name.
    // This handles crash-restart scenarios where the PID file is stale or absent.
    let cleanupCmd = "killall -9 HiddifyCoreHelper 2>/dev/null; true"

    let shellCmd =
      "\(cleanupCmd); " +
      "nohup \(shellQuote(helperPath)) \(helperArgs) >> \(shellQuote(logFile)) 2>&1 < /dev/null & echo $! > \(shellQuote(pidFile))"

    let appleScript =
      "do shell script \(appleScriptQuote(shellCmd)) with administrator privileges"

    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    task.arguments = ["-e", appleScript]

    task.terminationHandler = { process in
      let status = process.terminationStatus
      DispatchQueue.main.async {
        if status == 0 {
          result(nil)
        } else {
          result(FlutterError(
            code: "launch_failed",
            message: "Failed to launch Hiddify core helper (exit \(status))",
            details: status
          ))
        }
      }
    }

    do {
      try task.run()
    } catch {
      result(FlutterError(code: "launch_failed", message: error.localizedDescription, details: nil))
    }
  }

  // MARK: - stopCoreHelper

  private func stopCoreHelper(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any],
          let pid = args["pid"] as? Int else {
      result(FlutterError(code: "bad_args", message: "pid argument required", details: nil))
      return
    }

    // force=true → SIGKILL (stale-process cleanup), false → SIGTERM (graceful).
    let force = (args["force"] as? Bool) ?? false
    let signal = force ? "KILL" : "TERM"
    let shellCmd = "kill -\(signal) \(pid) 2>/dev/null; true"
    let appleScript =
      "do shell script \(appleScriptQuote(shellCmd)) with administrator privileges"

    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    task.arguments = ["-e", appleScript]

    task.terminationHandler = { process in
      DispatchQueue.main.async {
        // Return success regardless — if the process was already dead that's fine.
        result(nil)
      }
    }

    do {
      try task.run()
    } catch {
      // Swallow errors — a kill failure is not fatal from the UI side.
      result(nil)
    }
  }

  // MARK: - Helpers

  /// Resolves the path to the HiddifyCoreHelper binary embedded in the app
  /// bundle.  Works for both Debug (flutter run) and Release builds.
  private func resolveHelperPath() -> String? {
    // 1. Standard Resources lookup (covers Release and Debug Xcode builds).
    if let bundled = Bundle.main.path(forResource: "HiddifyCoreHelper", ofType: nil),
       FileManager.default.fileExists(atPath: bundled) {
      return bundled
    }

    if let executable = Bundle.main.executableURL {
      // 2. Sibling of the main executable (Contents/MacOS/).
      let sibling = executable
        .deletingLastPathComponent()
        .appendingPathComponent("HiddifyCoreHelper")
        .path
      if FileManager.default.fileExists(atPath: sibling) {
        return sibling
      }

      // 3. Resources relative to the executable (Contents/Resources/).
      let resources = executable
        .deletingLastPathComponent()
        .appendingPathComponent("../Resources/HiddifyCoreHelper")
        .standardized
        .path
      if FileManager.default.fileExists(atPath: resources) {
        return resources
      }
    }

    return nil
  }

  private func shellQuote(_ value: String) -> String {
    "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
  }

  /// Wraps a shell command in an AppleScript double-quoted string, escaping
  /// backslashes and double-quotes so `osascript -e` can parse it correctly.
  private func appleScriptQuote(_ value: String) -> String {
    let escaped = value
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\"", with: "\\\"")
    return "\"" + escaped + "\""
  }
}
