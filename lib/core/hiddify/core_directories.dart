import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class CoreDirectories {
  final Directory baseDir;
  final Directory workingDir;
  final Directory tempDir;

  const CoreDirectories({
    required this.baseDir,
    required this.workingDir,
    required this.tempDir,
  });

  static Future<CoreDirectories> create() async {
    final appSupport = await getApplicationSupportDirectory();
    final baseDir = Directory(p.join(appSupport.path, 'hiddify-core'));
    final workingDir = Directory(p.join(baseDir.path, 'working'));
    final tempDir = Directory(p.join(baseDir.path, 'temp'));

    for (final dir in [baseDir, workingDir, tempDir]) {
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
    }

    return CoreDirectories(
      baseDir: baseDir,
      workingDir: workingDir,
      tempDir: tempDir,
    );
  }
}
