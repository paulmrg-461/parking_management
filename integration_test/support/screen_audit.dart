import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/theme/tokens.dart';

/// Looks for what a large text breaks on the real screens: content that does
/// not fit (render overflows) and touch targets under 48 dp. Real fonts are
/// needed, so it only runs on a device: the font of `flutter test` is much
/// wider than any other.
class ScreenAudit {
  ScreenAudit(this._tester);

  final WidgetTester _tester;
  final problems = <String>{};
  FlutterExceptionHandler? _previous;
  String _screen = '';

  /// Collects the overflows instead of failing at the first one.
  void start() {
    _previous = FlutterError.onError;
    FlutterError.onError = (details) {
      final text = details.exceptionAsString();
      if (!text.contains('overflowed')) {
        _previous?.call(details);
        return;
      }
      final widget = details
          .toDiagnosticsNode()
          .toStringDeep()
          .split('\n')
          .where((line) => line.contains('.dart:') && !line.contains('#'))
          .firstOrNull;
      problems.add('$_screen: ${text.split('\n').first} ${widget?.trim()}');
    };
  }

  void stop() => FlutterError.onError = _previous;

  /// Checks the visible [screen], page by page down to its end.
  Future<void> check(String screen, {bool scroll = true}) async {
    _screen = screen;
    await _pump();
    _checkTargets();
    final position = scroll ? _mainScroll() : null;
    if (position == null) {
      return;
    }
    while (position.pixels < position.maxScrollExtent) {
      position.jumpTo(
        (position.pixels + position.viewportDimension * .7).clamp(
          0,
          position.maxScrollExtent,
        ),
      );
      await _pump(frames: 4);
      _checkTargets();
    }
    position.jumpTo(0);
    await _pump(frames: 4);
  }

  /// By default, as long as a page or dialog takes to come in.
  Future<void> _pump({int frames = 30}) async {
    for (var frame = 0; frame < frames; frame++) {
      await _tester.pump(const Duration(milliseconds: 16));
    }
  }

  /// The largest vertical one a finger can reach (a dialog hides its page).
  ScrollPosition? _mainScroll() {
    ScrollPosition? main;
    var largest = 0.0;
    for (final element in find.byType(Scrollable).hitTestable().evaluate()) {
      final state = (element as StatefulElement).state as ScrollableState;
      final area = element.size!.width * element.size!.height;
      final isPage = axisDirectionToAxis(state.axisDirection) == Axis.vertical;
      if (isPage && area > largest) {
        largest = area;
        main = state.position;
      }
    }
    return main;
  }

  void _checkTargets() {
    final view = _tester.view;
    final root = _tester
        .renderObject(find.byType(View).first)
        .owner
        ?.semanticsOwner
        ?.rootSemanticsNode;
    final owner = RendererBinding.instance.renderViews
        .firstWhere((candidate) => candidate.flutterView == view)
        .owner;
    _visit(root ?? owner!.semanticsOwner!.rootSemanticsNode!);
  }

  void _visit(SemanticsNode node) {
    node.visitChildren((child) {
      _visit(child);
      return true;
    });
    final data = node.getSemanticsData();
    final tappable =
        data.hasAction(SemanticsAction.tap) ||
        data.hasAction(SemanticsAction.longPress);
    if (!tappable ||
        node.isMergedIntoParent ||
        data.flagsCollection.isHidden ||
        data.flagsCollection.isLink ||
        _isCutByScroll(node)) {
      return;
    }
    const least = Layout.minTouch - .01;
    if (node.rect.width < least || node.rect.height < least) {
      final size =
          '${node.rect.width.toStringAsFixed(1)}x'
          '${node.rect.height.toStringAsFixed(1)}';
      final name = '${data.label} ${data.tooltip} ${data.value}'
          .replaceAll('\n', ' ')
          .trim();
      problems.add('$_screen: target $size "$name"');
    }
  }

  /// A row half way out of its list is as tall as what shows of it.
  static bool _isCutByScroll(SemanticsNode node) {
    final clip = node.parentPaintClipRect;
    return clip != null &&
        (node.rect.top <= clip.top || node.rect.bottom >= clip.bottom);
  }
}
