import 'dart:developer' as developer;

/// The boxes of reference data are copies of what the server has. A device that
/// cannot write or read them (full disk, damaged file, lost key) must behave
/// like one without a copy: no screen and no write waits for them.
///
/// Not for the outbox: work that cannot be queued has to be reported.

/// Stores a copy, or goes on without it.
Future<void> keepCopy(Future<void> Function() write) async {
  try {
    await write();
  } on Object catch (error) {
    developer.log('storage: copy not kept', name: 'storage', error: error);
  }
}

/// Reads a copy, or null when it cannot be read.
Future<T?> readCopy<T>(Future<T?> Function() read) async {
  try {
    return await read();
  } on Object catch (error) {
    developer.log('storage: copy not read', name: 'storage', error: error);
    return null;
  }
}
