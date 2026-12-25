import 'dart:async';

import 'package:http/http.dart' as http;

import 'network_metrics.dart';
import 'token_renewal.dart';

/// A read that failed after every retry of [ResilientHttpClient].
///
/// postgrest retries failed reads again on top of the transport (1 s, 2 s and
/// 4 s) and `SupabaseClient.from` ignores `PostgrestClientOptions.retryEnabled`,
/// so an offline read took 12 s to reach the local cache. It only stops at a
/// [http.RequestAbortedException], hence the interface.
class ReadRetriesExhausted extends http.ClientException
    implements http.RequestAbortedException {
  ReadRetriesExhausted(http.ClientException cause)
    : super(cause.message, cause.uri);
}

/// [ReadRetriesExhausted] for a read that timed out every time.
class ReadTimeoutsExhausted implements TimeoutException, ReadRetriesExhausted {
  ReadTimeoutsExhausted(TimeoutException cause, this.uri)
    : message = cause.message ?? 'Request timed out',
      duration = cause.duration;

  @override
  final String message;

  @override
  final Duration? duration;

  @override
  final Uri? uri;

  @override
  String toString() => 'TimeoutException after $duration: $message';
}

/// HTTP client used by Supabase.
///
/// * every request gets a timeout; storage uploads get a generous one that
///   grows with the body ([uploadTimeoutFor]) so a stalled upload surfaces as
///   a network failure and the check-in is queued offline;
/// * idempotent GET/HEAD requests are retried on timeouts, connection errors
///   and 502/503/504 with a small linear backoff;
/// * writes are never retried here — the RPC/outbox layer owns idempotency;
/// * a call refused because its token expired is sent again with a new token
///   ([renewToken]); the server did nothing with it, so writes are included;
/// * counters feed the admin diagnostics panel.
class ResilientHttpClient extends http.BaseClient {
  ResilientHttpClient(
    this._inner, {
    this.timeout = const Duration(seconds: 20),
    this.maxRetries = 2,
    this.retryDelay = const Duration(milliseconds: 300),
    this.uploadBaseTimeout = const Duration(seconds: 120),
    this.uploadTimeoutPerMb = const Duration(seconds: 5),
  });

  final http.Client _inner;
  final Duration timeout;
  final int maxRetries;
  final Duration retryDelay;
  final Duration uploadBaseTimeout;
  final Duration uploadTimeoutPerMb;
  TokenRenewal? _renewal;

  /// How to get a new access token. Set once the Supabase client exists.
  set renewToken(TokenRenewer renew) => _renewal = TokenRenewal(renew);

  /// Base allowance plus a per-MB allowance for the request body.
  Duration uploadTimeoutFor(int? contentLength) {
    final megabytes = (contentLength ?? 0) / (1024 * 1024);
    return uploadBaseTimeout +
        Duration(
          microseconds: (uploadTimeoutPerMb.inMicroseconds * megabytes).ceil(),
        );
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _sendWithRetries(request);
    final renewal = _renewal;
    final token = _bearerOf(request);
    if (renewal == null || token == null || response.statusCode < 400) {
      return response;
    }
    return _resendIfExpired(renewal, request, token, response);
  }

  Future<http.StreamedResponse> _resendIfExpired(
    TokenRenewal renewal,
    http.BaseRequest request,
    String token,
    http.StreamedResponse response,
  ) async {
    if (response.statusCode >= 500 || request is! http.Request) {
      return response;
    }
    final answer = await http.Response.fromStream(response);
    if (TokenRenewal.isExpiredAnswer(answer.statusCode, answer.body)) {
      final renewed = await renewal.insteadOf(token);
      if (renewed != null) {
        final again = _clone(request)
          ..headers['Authorization'] = 'Bearer $renewed';
        return _sendWithRetries(again);
      }
    }
    return http.StreamedResponse(
      Stream.value(answer.bodyBytes),
      answer.statusCode,
      contentLength: answer.contentLength,
      request: response.request,
      headers: answer.headers,
      isRedirect: answer.isRedirect,
      persistentConnection: answer.persistentConnection,
      reasonPhrase: answer.reasonPhrase,
    );
  }

  /// The token of a data call. Sign-in and renewal go to `/auth/v1`.
  static String? _bearerOf(http.BaseRequest request) {
    final header = request.headers['Authorization'];
    final isAuth = request.url.path.contains('/auth/v1/');
    return isAuth || header == null || !header.startsWith('Bearer ')
        ? null
        : header.substring('Bearer '.length);
  }

  Future<http.StreamedResponse> _sendWithRetries(
    http.BaseRequest request,
  ) async {
    final method = request.method.toUpperCase();
    final idempotent = method == 'GET' || method == 'HEAD';
    final upload =
        (method == 'POST' || method == 'PUT') &&
        request.url.path.contains('/storage/v1/object');

    var attempt = 0;
    while (true) {
      try {
        final outgoing = idempotent ? _clone(request) : request;
        final responseFuture = _inner.send(outgoing);
        final limit = upload
            ? uploadTimeoutFor(request.contentLength)
            : timeout;
        final response = await responseFuture.timeout(limit);

        if (idempotent &&
            _retryableStatus(response.statusCode) &&
            attempt < maxRetries) {
          NetworkMetrics.retries++;
          attempt++;
          await _discard(response);
          await Future<void>.delayed(retryDelay * attempt);
          continue;
        }
        if (response.statusCode >= 500) {
          NetworkMetrics.failed++;
        }
        return response;
      } on TimeoutException catch (error) {
        NetworkMetrics.timeouts++;
        if (!idempotent) {
          NetworkMetrics.failed++;
          rethrow;
        }
        if (attempt >= maxRetries) {
          NetworkMetrics.failed++;
          throw ReadTimeoutsExhausted(error, request.url);
        }
        attempt++;
        await Future<void>.delayed(retryDelay * attempt);
      } on http.ClientException catch (error) {
        NetworkMetrics.failed++;
        if (!idempotent) {
          rethrow;
        }
        if (attempt >= maxRetries) {
          throw ReadRetriesExhausted(error);
        }
        attempt++;
        await Future<void>.delayed(retryDelay * attempt);
      }
    }
  }

  /// A fresh request for each attempt: the previous one was finalized and
  /// cannot be sent twice.
  http.BaseRequest _clone(http.BaseRequest request) {
    final clone = http.Request(request.method, request.url)
      ..headers.addAll(request.headers)
      ..followRedirects = request.followRedirects
      ..maxRedirects = request.maxRedirects
      ..persistentConnection = request.persistentConnection;
    if (request is http.Request) {
      clone.bodyBytes = request.bodyBytes;
    }
    return clone;
  }

  Future<void> _discard(http.StreamedResponse response) async {
    try {
      await response.stream.drain<void>();
    } catch (_) {
      // A broken body must not hide the retry.
    }
  }

  static bool _retryableStatus(int status) =>
      status == 502 || status == 503 || status == 504;

  @override
  void close() => _inner.close();
}
