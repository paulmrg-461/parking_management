/// One CSV cell (RFC 4180 quoting) that a spreadsheet cannot run as a formula.
///
/// The exports carry text typed by anonymous customers (the name of a web
/// booking), so a value that starts like a formula gets a leading apostrophe,
/// which Excel, Sheets and LibreOffice show as plain text. Numbers stay as
/// they are.
String csvCell(Object? value) {
  final text = csvText(value);
  return text.contains(RegExp('[",;\n\r]')) ? csvQuoted(text) : text;
}

/// [csvCell] with the quotes always on.
String csvQuotedCell(Object? value) => csvQuoted(csvText(value));

String csvQuoted(String text) => '"${text.replaceAll('"', '""')}"';

/// The formula guard alone, without quoting.
String csvText(Object? value) {
  final text = (value ?? '').toString();
  final formula =
      text.startsWith(RegExp('[=+\\-@\t\r]')) &&
      !RegExp(r'^-?\d+(\.\d+)?$').hasMatch(text);
  return formula ? "'$text" : text;
}
