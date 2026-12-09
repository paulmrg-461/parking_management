import 'package:intl/intl.dart';

import '../l10n/l10n.dart';
import '../money/money.dart';

/// Locale-aware display formatting: dates follow the app locale
/// (`5/9/2026 14:07`); money follows the lot currency (see [Money]).
abstract final class Formatters {
  static String dateTime(DateTime value) =>
      DateFormat.yMd(formatLocale).add_Hm().format(value.toLocal());

  /// Receipt-style timestamp: `25/09/2026 14:07:05` (leading zeros + seconds).
  static String dateTimeFull(DateTime value) =>
      DateFormat('dd/MM/yyyy HH:mm:ss', formatLocale).format(value.toLocal());

  static String date(DateTime value) =>
      DateFormat.yMd(formatLocale).format(value.toLocal());

  /// Range label for exported PDFs. The built-in Helvetica font has no em/en
  /// dash glyph, so PDFs must use the ASCII hyphen (on-screen labels may keep
  /// the typographic dash).
  static String pdfDateRange(DateTime start, DateTime end) =>
      '${date(start)} - ${date(end)}';

  static String time(DateTime value) =>
      DateFormat.Hm(formatLocale).format(value.toLocal());

  static String money(int amount) => Money.format(amount);

  /// `2 h 05 min` / `35 min`; negative durations clamp to zero.
  static String duration(AppLocalizations l10n, Duration value) {
    final minutes = value.isNegative ? 0 : value.inMinutes;
    final hours = minutes ~/ 60;
    return hours == 0
        ? l10n.durationMinutes(minutes)
        : l10n.durationHoursMinutes(hours, minutes % 60);
  }

  /// Human-readable size for diagnostics/storage counters.
  static String bytes(int value) {
    if (value < 1024) {
      return '$value B';
    }
    const units = ['KB', 'MB', 'GB', 'TB'];
    var size = value / 1024;
    var unit = 0;
    while (size >= 1024 && unit < units.length - 1) {
      size /= 1024;
      unit++;
    }
    return '${size.toStringAsFixed(size >= 10 ? 0 : 1)} ${units[unit]}';
  }
}
