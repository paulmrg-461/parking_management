import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/receipt/evidence_link.dart';

void main() {
  test('Success: builds the public URL with the plate as key', () {
    final url = publicEvidenceUrl(43, base: 'https://app.example.com/');

    expect(url, 'https://app.example.com/evidence?session=43');
  });

  test('Failure: without an app URL there is nothing to print', () {
    expect(publicEvidenceUrl(43, base: ''), isNull);
  });

  test('Security: the link never carries anything but session and plate', () {
    final uri = publicEvidenceUri(43, base: 'https://app.test')!;

    expect(uri.queryParameters.keys.toSet(), {'session'});
    expect(uri.queryParameters['session'], '43');
  });

  test('Success: with a token the link is /evidence?t=<token> only', () {
    final uri = publicEvidenceUri(43, base: 'https://app.test', token: 'ab12')!;

    expect(uri.toString(), 'https://app.test/evidence?t=ab12');
    expect(uri.queryParameters.keys.toSet(), {'t'});
  });

  test('Failure: an empty token falls back to the legacy link', () {
    final url = publicEvidenceUrl(43, base: 'https://app.test', token: '');

    expect(url, 'https://app.test/evidence?session=43');
  });
}
