import 'dart:developer' as dev;

import 'package:hive_flutter/hive_flutter.dart';

const _tag = 'HiveBoxOpener';

/// Opens a Hive box with retry, corrupt-key purge, and recreate fallback.
Future<Box<T>> openHiveBoxSafely<T>(String name) async {
  try {
    return await Hive.openBox<T>(name);
  } catch (e, st) {
    dev.log(
      'Hive box "$name" open failed — attempting soft recovery',
      name: _tag,
      error: e,
      stackTrace: st,
      level: 900,
    );
  }

  await _closeBoxIfOpen(name);

  try {
    return await Hive.openBox<T>(name);
  } catch (e, st) {
    dev.log(
      'Hive box "$name" retry failed — attempting key purge',
      name: _tag,
      error: e,
      stackTrace: st,
      level: 900,
    );
  }

  await _closeBoxIfOpen(name);

  try {
    final box = await Hive.openBox<T>(name);
    await _purgeUnreadableKeys(box, name);
    return box;
  } catch (e, st) {
    dev.log(
      'Hive box "$name" purge failed — recreating from disk',
      name: _tag,
      error: e,
      stackTrace: st,
      level: 1000,
    );
  }

  await _closeBoxIfOpen(name);
  await Hive.deleteBoxFromDisk(name);
  return Hive.openBox<T>(name);
}

Future<void> _closeBoxIfOpen(String name) async {
  if (!Hive.isBoxOpen(name)) return;
  try {
    await Hive.box(name).close();
  } catch (e, st) {
    dev.log(
      'Failed to close Hive box "$name"',
      name: _tag,
      error: e,
      stackTrace: st,
      level: 900,
    );
  }
}

Future<void> _purgeUnreadableKeys<T>(Box<T> box, String name) async {
  final keys = List<dynamic>.from(box.keys);
  var removed = 0;

  for (final key in keys) {
    try {
      final value = box.get(key);
      if (value == null && box.containsKey(key)) {
        await box.delete(key);
        removed++;
      }
    } catch (e, st) {
      dev.log(
        'Removing unreadable Hive entry "$key" from "$name"',
        name: _tag,
        error: e,
        stackTrace: st,
        level: 900,
      );
      try {
        await box.delete(key);
        removed++;
      } catch (deleteError, deleteSt) {
        dev.log(
          'Failed to delete corrupt Hive entry "$key" from "$name"',
          name: _tag,
          error: deleteError,
          stackTrace: deleteSt,
          level: 1000,
        );
      }
    }
  }

  if (removed > 0) {
    dev.log(
      'Purged $removed corrupt entries from Hive box "$name"',
      name: _tag,
      level: 800,
    );
  }
}
