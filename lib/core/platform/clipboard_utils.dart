import 'dart:io';

import 'package:flutter/services.dart';

/// Reads text from the clipboard.
///
/// On macOS the app runs as root (required for TUN). Root processes are in a
/// different bootstrap namespace and cannot reach the user's NSPasteboard via
/// the standard Flutter [Clipboard] API. We try the native API first (works
/// for non-root and for root processes that happen to inherit the session
/// bootstrap), then fall back to `launchctl asuser <uid> pbpaste` which runs
/// pbpaste inside the console user's launchd session where the pasteboard
/// service lives.
Future<String?> readClipboardText() async {
  if (Platform.isMacOS) {
    // Try native API first — works for regular (non-root) GUI processes.
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = data?.text?.trim();
      if (text != null && text.isNotEmpty) return text;
    } catch (_) {}

    // Root process fallback: run pbpaste inside the user's launchd session.
    if (_isRoot()) {
      return _pbpasteViaLaunchctl();
    }
    return null;
  }

  final data = await Clipboard.getData(Clipboard.kTextPlain);
  final text = data?.text?.trim();
  return (text == null || text.isEmpty) ? null : text;
}

// ── helpers ──────────────────────────────────────────────────────────────────

bool _isRoot() {
  try {
    // Use full path — PATH may be minimal inside an osascript-elevated process.
    final r = Process.runSync('/usr/bin/id', ['-u']);
    return r.exitCode == 0 && r.stdout.toString().trim() == '0';
  } catch (_) {
    return false;
  }
}

/// Reads the clipboard by running pbpaste inside the GUI user's launchd
/// session with `launchctl asuser <uid> pbpaste`. This gives pbpaste access
/// to the per-user pasteboard service that root's bootstrap namespace lacks.
Future<String?> _pbpasteViaLaunchctl() async {
  // Identify the console user.
  final statResult = await Process.run(
    '/usr/bin/stat', ['-f', '%Su', '/dev/console'],
  );
  if (statResult.exitCode != 0) return null;
  final user = statResult.stdout.toString().trim();
  if (user.isEmpty || user == 'root') return null;

  // Resolve the user's UID (launchctl asuser wants the numeric uid).
  final idResult = await Process.run('/usr/bin/id', ['-u', user]);
  if (idResult.exitCode != 0) return null;
  final uid = idResult.stdout.toString().trim();
  if (uid.isEmpty) return null;

  // Run pbpaste in the user's launchd session so it can reach pbs (pasteboard server).
  final lcResult = await Process.run(
    '/bin/launchctl', ['asuser', uid, '/usr/bin/pbpaste'],
  );
  if (lcResult.exitCode == 0) {
    final text = lcResult.stdout.toString().trim();
    if (text.isNotEmpty) return text;
  }

  // Fallback: sudo -n (no-password) to user. Root never needs a password here.
  final sudoResult = await Process.run(
    '/usr/bin/sudo', ['-n', '-u', user, '/usr/bin/pbpaste'],
  );
  if (sudoResult.exitCode == 0) {
    final text = sudoResult.stdout.toString().trim();
    if (text.isNotEmpty) return text;
  }

  return null;
}
