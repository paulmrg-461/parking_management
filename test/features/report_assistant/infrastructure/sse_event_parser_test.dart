import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:parking_management/features/report_assistant/domain/entities/assistant_progress.dart';
import 'package:parking_management/features/report_assistant/infrastructure/sse_event_parser.dart';

Stream<List<int>> chunks(List<String> values) async* {
  for (final value in values) {
    yield utf8.encode(value);
  }
}

void main() {
  test('parses events split across chunks and ignores keepalives', () async {
    final events = await parseAssistantSse(
      chunks([
        ': keepalive\n\nevent: started\ndata: {"request_id": 7}\n\nevent: too',
        'l\ndata: {"call_id":"c1","tool":"get_revenue_report","state":"done","ms":5}\n\n',
      ]),
    ).toList();

    expect(events.first, isA<AssistantStarted>());
    expect(events.last, isA<AssistantToolEvent>());
    expect((events.last as AssistantToolEvent).progress.state, ToolState.done);
  });

  test('handles CRLF and malformed JSON', () async {
    final events = await parseAssistantSse(
      chunks(['event: answer\r\ndata: not-json\r\n\r\n']),
    ).toList();
    expect(events.single, isA<AssistantMalformed>());
  });

  test('parses answer and done with the remaining budget', () async {
    final events = await parseAssistantSse(
      chunks([
        'event: answer\ndata: {"status":"answered","headline":"x","figures":[]}\n\n',
        'event: done\ndata: {"iterations":1,"tool_calls":0,"remaining":{"requests":99,"tokens":9}}\n\n',
      ]),
    ).toList();

    expect(events.first.runtimeType.toString(), 'AssistantAnswered');
    expect((events.last as AssistantDone).remainingRequests, 99);
  });

  group('chunk boundaries', () {
    const block =
        ': keepalive\r\n\r\n'
        'event: tool\r\ndata: {"call_id":"c1","tool":"año €","state":"done"}'
        '\r\n\r\n'
        'event: done\r\ndata: {"remaining":{"requests":9}}\r\n\r\n';

    Future<void> expectSameEvents(List<List<int>> parts) async {
      final events = await parseAssistantSse(Stream.fromIterable(parts))
          .toList();
      expect(events, hasLength(2));
      expect((events.first as AssistantToolEvent).progress.tool, 'año €');
      expect((events.last as AssistantDone).remainingRequests, 9);
    }

    test('any split, even inside a line, a CRLF or a character', () async {
      final bytes = utf8.encode(block);
      for (var at = 0; at <= bytes.length; at++) {
        await expectSameEvents([bytes.sublist(0, at), bytes.sublist(at)]);
      }
    });

    test('one byte at a time', () async {
      await expectSameEvents([
        for (final byte in utf8.encode(block)) [byte],
      ]);
    });

    test('a final event without a trailing blank line', () async {
      final events = await parseAssistantSse(
        chunks(['event: started\ndata: {"request_id": 7}']),
      ).toList();

      expect(events, const [AssistantStarted(7)]);
    });

    test('keepalive comments alone give no event', () async {
      final events = await parseAssistantSse(
        chunks([': keepalive\n\n', ': keepalive\n\n', ': keep']),
      ).toList();

      expect(events, isEmpty);
    });
  });

  test('Failure: a broken connection drops the unfinished event', () async {
    final source = StreamController<List<int>>();
    final received = <Object>[];
    final finished = Completer<void>();
    parseAssistantSse(source.stream)
        .listen(received.add, onError: received.add, onDone: finished.complete);
    source
      ..add(utf8.encode('event: started\ndata: {"request_id": 7}\n\n'))
      ..add(utf8.encode('event: done\ndata: {}'))
      ..addError('reset');
    unawaited(source.close());
    await finished.future;

    expect(received, [const AssistantStarted(7), 'reset']);
  });

  test('Success: cancel stops the bytes without another event', () async {
    var stopped = false;
    final source = StreamController<List<int>>(onCancel: () => stopped = true);
    addTearDown(source.close);
    final subscription = parseAssistantSse(source.stream).listen((_) {});
    source.add(utf8.encode('event: started\ndata: {"request_id": 7}\n\neve'));
    await pumpEventQueue();

    unawaited(subscription.cancel());
    await pumpEventQueue();

    expect(stopped, isTrue);
  });
}
