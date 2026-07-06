import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:vless_vpn_app/core/storage/hive_box_opener.dart';

void main() {
  setUp(() async {
    Hive.init('./.dart_tool/hive_test');
  });

  tearDown(() async {
    if (Hive.isBoxOpen('test_box')) {
      await Hive.box<String>('test_box').close();
    }
    try {
      await Hive.deleteBoxFromDisk('test_box');
    } catch (_) {}
  });

  test('openHiveBoxSafely opens a new box', () async {
    final box = await openHiveBoxSafely<String>('test_box');
    expect(box.isOpen, isTrue);
    await box.put('k', 'v');
    expect(box.get('k'), 'v');
  });
}
