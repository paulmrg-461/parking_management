import 'dart:developer' as developer;

import 'package:flutter/foundation.dart';

import 'hive_encryption.dart';

import 'package:hive_ce/hive_ce.dart';
import 'package:path_provider/path_provider.dart';

import '../lot/lot_context.dart';
import 'key_value_store.dart';

class HiveKeyValueStore implements KeyValueStore {
  HiveKeyValueStore({this.pathProvider});

  final Future<String> Function()? pathProvider;

  bool _initialized = false;

  Future<String> _resolvePath() async {
    final provider = pathProvider;
    if (provider != null) {
      return provider();
    }
    if (kIsWeb) {
      return '';
    }
    final dir = await getApplicationDocumentsDirectory();
    return dir.path;
  }

  @override
  Future<void> init() async {
    if (_initialized) {
      return;
    }
    Hive.init(await _resolvePath());
    // `get()` is synchronous and only reads already-open boxes. Open the
    // preference box here so theme/locale/auto-lock survive a process restart
    // (previously it only opened lazily on the first `put`). The `cache` box
    // holds the offline dashboard snapshot and is read on a failed load.
    await _openIfReadable('preferences');
    await _openIfReadable('cache');
    // Active lot and role: `LotContext.restore` reads them at boot, and offline
    // there is no other source, so queued writes would leave without a lot.
    await _openIfReadable(LotContext.box);
    _initialized = true;
  }

  /// This runs before the first frame: an exception here is an app that never
  /// starts. A box that stays closed reads as empty; the vault reports it.
  Future<void> _openIfReadable(String box) async {
    try {
      await openEncryptedBox<Object?>(box);
    } on Object catch (error) {
      developer.log('storage: $box not opened', name: 'storage', error: error);
    }
  }

  @override
  Future<void> close() async {
    await Hive.close();
    _initialized = false;
  }

  @override
  Future<void> put(String box, String key, Object? value) async {
    final opened = await openEncryptedBox<Object?>(box);
    await opened.put(key, value);
  }

  @override
  Object? get(String box, String key) {
    if (!Hive.isBoxOpen(box)) {
      return null;
    }
    return Hive.box<Object?>(box).get(key);
  }

  @override
  Future<void> remove(String box, String key) async {
    final opened = await openEncryptedBox<Object?>(box);
    await opened.delete(key);
  }
}
