import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/utils/csv.dart';

void main() {
  test('Success: plain text and numbers stay as they are', () {
    expect(csvCell('ABC123'), 'ABC123');
    expect(csvCell(-1500), '-1500');
    expect(csvCell('-50.50'), '-50.50');
    expect(csvCell(null), '');
  });

  test('Failure: separators, quotes and line breaks are quoted', () {
    expect(csvCell('a,b"c'), '"a,b""c"');
    expect(csvCell('a\r\nb'), '"a\r\nb"');
    expect(csvQuotedCell('x'), '"x"');
  });

  test('Security: a value cannot start a formula', () {
    for (final start in ['=', '+', '-', '@', '\t']) {
      expect(csvText('${start}HYPERLINK(1)'), "'${start}HYPERLINK(1)");
    }
    expect(
      csvCell('=HYPERLINK("https://evil.test","x")'),
      '"\'=HYPERLINK(""https://evil.test"",""x"")"',
    );
    expect(csvQuotedCell('=1+1'), '"\'=1+1"');
  });
}
