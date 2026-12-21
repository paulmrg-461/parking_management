import 'package:flutter/foundation.dart';

/// Web and desktop platforms (keyboard first); touch devices keep the
/// keyboard closed until the operator taps a field.
bool get isDesktopLike =>
    kIsWeb ||
    switch (defaultTargetPlatform) {
      TargetPlatform.linux ||
      TargetPlatform.macOS ||
      TargetPlatform.windows => true,
      _ => false,
    };
