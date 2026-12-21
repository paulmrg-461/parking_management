import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/utils/platform_hints.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  for (final platform in [
    TargetPlatform.linux,
    TargetPlatform.macOS,
    TargetPlatform.windows,
  ]) {
    test('Success: $platform is keyboard first', () {
      debugDefaultTargetPlatformOverride = platform;
      expect(isDesktopLike, isTrue);
    });
  }

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('Failure: $platform does not autofocus', () {
      debugDefaultTargetPlatformOverride = platform;
      expect(isDesktopLike, isFalse);
    });
  }
}
