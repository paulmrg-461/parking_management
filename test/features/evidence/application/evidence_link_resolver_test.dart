import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/core/error/failure.dart';
import 'package:parking_management/features/evidence/application/evidence_link_resolver.dart';
import 'package:parking_management/features/evidence/domain/repositories/session_access_token_repository.dart';

class _FakeTokens implements SessionAccessTokenRepository {
  _FakeTokens({this.token, this.error});

  final String? token;
  final Object? error;
  int calls = 0;

  @override
  Future<String> tokenFor(int sessionId) async {
    calls++;
    final failure = error;
    if (failure != null) {
      throw failure;
    }
    return token!;
  }
}

void main() {
  const base = 'https://app.test';

  test('Success: the receipt link carries the session token', () async {
    final resolver = EvidenceLinkResolver(_FakeTokens(token: 'a' * 32), base);

    expect(await resolver.urlFor(7), 'https://app.test/evidence?t=${'a' * 32}');
  });

  test('Failure: offline falls back to the legacy session link', () async {
    final resolver = EvidenceLinkResolver(
      _FakeTokens(error: const NetworkFailure()),
      base,
    );

    expect(await resolver.urlFor(7), 'https://app.test/evidence?session=7');
  });

  test('Security: an unexpected error never leaks and never blocks', () async {
    final resolver = EvidenceLinkResolver(
      _FakeTokens(error: StateError('boom')),
      base,
    );

    expect(await resolver.urlFor(7), 'https://app.test/evidence?session=7');
  });

  test('Failure: without an app URL there is no link and no request', () async {
    final tokens = _FakeTokens(token: 'x');
    final resolver = EvidenceLinkResolver(tokens, '');

    expect(await resolver.urlFor(7), isNull);
    expect(tokens.calls, 0);
  });
}
