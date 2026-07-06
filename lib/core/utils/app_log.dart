import 'dart:developer' as dev;
import 'dart:io';

/// Logs visible in `adb logcat -s flutter` and IDE console.
void appLog(String tag, String message, {int level = 800}) {
  // Flutter on Android always routes print() to the `flutter` log tag.
  // ignore: avoid_print
  print('[$tag] $message');
  dev.log(message, name: tag, level: level);
}

void appLogError(String tag, String message) =>
    appLog(tag, message, level: 1000);
