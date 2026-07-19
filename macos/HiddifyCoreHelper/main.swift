import Foundation
import Darwin

private let pidFilePath = "/tmp/kifi_helper.pid"

// ── Daemonize FIRST, before loading the Go dylib. ────────────────────────────
//
// The helper is launched through `osascript … with administrator privileges`,
// whose privileged session is torn down as soon as the shell command returns.
// A plain `nohup … &` child inherits that session and is killed with it
// (the console shows "nohup: can't detach from console"), so the gRPC server
// never comes up.
//
// Swift's SDK marks fork() unavailable, so instead we re-exec a detached copy
// of ourselves via posix_spawn with POSIX_SPAWN_SETSID (new session, no
// controlling terminal).  The original session-bound process then exits, which
// lets the `do shell script` call return immediately while the detached daemon
// keeps running.  An env marker stops the re-exec from recursing.
private func daemonizeViaReexec() {
  if ProcessInfo.processInfo.environment["KIFI_HELPER_DAEMON"] == "1" {
    return // we are already the detached daemon copy
  }

  var attr: posix_spawnattr_t?
  posix_spawnattr_init(&attr)
  // POSIX_SPAWN_SETSID: run the spawned child in a brand-new session.
  posix_spawnattr_setflags(&attr, Int16(POSIX_SPAWN_SETSID))

  let execPath = CommandLine.arguments[0]
  var argv: [UnsafeMutablePointer<CChar>?] =
    CommandLine.arguments.map { strdup($0) }
  argv.append(nil)

  var environment = ProcessInfo.processInfo.environment
  environment["KIFI_HELPER_DAEMON"] = "1"
  var envp: [UnsafeMutablePointer<CChar>?] =
    environment.map { strdup("\($0.key)=\($0.value)") }
  envp.append(nil)

  var childPid: pid_t = 0
  // stdout/stderr are already redirected to the log file by the launching
  // shell; the spawned child inherits those descriptors (no file_actions).
  let rc = posix_spawn(&childPid, execPath, nil, &attr, &argv, &envp)
  posix_spawnattr_destroy(&attr)

  if rc != 0 {
    fputs("daemonize posix_spawn failed: \(rc)\n", stderr)
    _exit(6)
  }
  _exit(0) // original process exits; the detached daemon continues
}

daemonizeViaReexec()

typealias SetupFn = @convention(c) (
  UnsafePointer<CChar>?,
  UnsafePointer<CChar>?,
  UnsafePointer<CChar>?,
  Int32,
  UnsafePointer<CChar>?,
  UnsafePointer<CChar>?,
  Int32,
  Int32
) -> UnsafeMutablePointer<CChar>?

private let setupModeGrpcNormalInsecure: Int32 = 3
private let grpcPort = 17078

private func generateSecret(length: Int) -> String {
  let chars = Array("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
  return String((0..<length).map { _ in chars.randomElement()! })
}

private func resolveDylibPath() -> String? {
  let executable = Bundle.main.executableURL?.path ?? CommandLine.arguments[0]
  let directory = (executable as NSString).deletingLastPathComponent
  let candidates = [
    (directory as NSString).appendingPathComponent("../Frameworks/hiddify-core.dylib"),
    (directory as NSString).appendingPathComponent("hiddify-core.dylib"),
  ]

  for candidate in candidates {
    let normalized = (candidate as NSString).standardizingPath
    if FileManager.default.fileExists(atPath: normalized) {
      return normalized
    }
  }
  return nil
}

guard CommandLine.arguments.count >= 4 else {
  fputs("usage: HiddifyCoreHelper <baseDir> <workingDir> <tempDir> [debug] [parentPid]\n", stderr)
  exit(1)
}

let baseDir = CommandLine.arguments[1]
let workingDir = CommandLine.arguments[2]
let tempDir = CommandLine.arguments[3]
let debug = CommandLine.arguments.count > 4 ? (Int32(CommandLine.arguments[4]) ?? 0) : 0
let parentPid: pid_t = CommandLine.arguments.count > 5
  ? (pid_t(CommandLine.arguments[5]) ?? 0)
  : 0

// We daemonized above, so the shell's `$!` no longer points at us — write our
// own (post-fork) PID for the app's lifecycle management.
try? "\(getpid())".write(toFile: pidFilePath, atomically: true, encoding: .utf8)

// Watch the launching app: when it exits, tear ourselves down.  This lets the
// app quit without having to re-prompt for an admin password just to kill a
// root-owned helper.
if parentPid > 0 {
  Thread.detachNewThread {
    while true {
      // kill(pid, 0) returns -1/ESRCH once the process no longer exists.
      if kill(parentPid, 0) != 0 { exit(0) }
      Thread.sleep(forTimeInterval: 2)
    }
  }
}

guard let dylibPath = resolveDylibPath() else {
  fputs("hiddify-core.dylib not found\n", stderr)
  exit(2)
}

guard let handle = dlopen(dylibPath, RTLD_NOW) else {
  fputs("dlopen failed: \(String(cString: dlerror()))\n", stderr)
  exit(3)
}

guard let symbol = dlsym(handle, "setup") else {
  fputs("setup symbol not found\n", stderr)
  exit(4)
}

let setup = unsafeBitCast(symbol, to: SetupFn.self)
let secret = generateSecret(length: 100)
let listen = "127.0.0.1:\(grpcPort)"

let errPtr = baseDir.withCString { base in
  workingDir.withCString { working in
    tempDir.withCString { temp in
      listen.withCString { listenPtr in
        secret.withCString { secretPtr in
          setup(base, working, temp, setupModeGrpcNormalInsecure, listenPtr, secretPtr, 0, debug)
        }
      }
    }
  }
}

if let errPtr = errPtr {
  let message = String(cString: errPtr)
  if !message.isEmpty {
    fputs("setup failed: \(message)\n", stderr)
    exit(5)
  }
}

fputs("Hiddify core helper listening on \(listen)\n", stdout)
RunLoop.main.run()
