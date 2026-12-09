/// Design tokens (8pt grid). Never hardcode spacing, radii or layout widths
/// in feature code: use these so the whole app keeps one visual rhythm.
abstract final class Space {
  /// Hairline gap between stacked texts (title + subtitle).
  static const xxs = 2.0;
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

abstract final class Radii {
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const pill = 999.0;
}

abstract final class Layout {
  /// Max width of page content (lists, dashboards).
  static const maxContent = 1080.0;

  /// Max width of single-column forms (login, check-in).
  static const maxForm = 560.0;

  /// Width at which the shell switches the bottom bar for the side navigation.
  static const railBreakpoint = 900.0;

  /// Content width at which the home moves the "inside" list to a side panel.
  static const homeSplit = 1000.0;

  /// Web side navigation: expanded and icon-only widths.
  static const sidebar = 264.0;
  static const sidebarCollapsed = 84.0;

  /// Minimum interactive size (Material / WCAG 2.5.5 target size).
  static const minTouch = 48.0;

  /// Evidence thumbnail edge.
  static const thumbnail = 96.0;

  /// Tonal icon tiles that lead a card header (large / compact).
  static const iconTile = 40.0;
  static const iconTileSm = 32.0;

  /// Standard glyph size inside navigation rows and tiles.
  static const navIcon = 20.0;

  /// Cap for dialogs that show forms or summaries on desktop.
  static const maxDialog = 520.0;
}

abstract final class Motion {
  static const short = Duration(milliseconds: 200);
}
