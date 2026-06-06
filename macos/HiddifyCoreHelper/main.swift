import Foundation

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
  fputs("usage: HiddifyCoreHelper <baseDir> <workingDir> <tempDir> [debug]\n", stderr)
  exit(1)
}

let baseDir = CommandLine.arguments[1]
let workingDir = CommandLine.arguments[2]
let tempDir = CommandLine.arguments[3]
let debug = CommandLine.arguments.count > 4 ? (Int32(CommandLine.arguments[4]) ?? 0) : 0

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
