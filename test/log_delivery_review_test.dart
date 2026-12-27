import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/api/sse_client.dart';
import 'package:oasx/modules/log/log_browser_models.dart';
import 'package:oasx/modules/log/log_projection.dart';
import 'package:oasx/modules/log/script_log_browser_controller.dart';

Map<String, dynamic> record(int n, [String body = '[点击] I_FIRE']) => {
  'file_name': '2026-12-21_demo.txt',
  'line_no': n,
  'offset': (n - 1) * 120,
  'byte_length': 120,
  'text': '12-21 17:00:01.123 |    INFO | $body',
  'task': 'Orochi',
};

void main() {
  test('stale manual stream keeps history and reports the gap', () {
    final controller = ScriptLogBrowserController(scriptName: 'demo');
    controller.autoScroll.value = false;
    controller.applyFreshWindow(
      ScriptLogWindow.fromJson({
        'lines': [record(1)],
      }),
    );
    controller.handleStreamEvent(
      ApiSseEvent(id: '', name: 'error', data: '{"code":"LOG_CURSOR_STALE"}'),
    );
    expect(controller.infoError.value, contains('位置已失效'));
    expect(controller.lines.single.lineNo, 1);
    controller.handleStreamEvent(
      ApiSseEvent(id: '', name: 'ready', data: '{"cursor":"fresh"}'),
    );
    expect(controller.infoError.value, isEmpty);
    expect(controller.liveCursor, 'fresh');
  });

  test('deduplicate replays by position only in all windows', () {
    final controller = ScriptLogBrowserController(scriptName: 'demo');
    controller.autoScroll.value = false;
    controller.applyFreshWindow(
      ScriptLogWindow.fromJson({
        'lines': [record(2), record(2)],
      }),
    );
    controller.prependOlderWindow(
      ScriptLogWindow.fromJson({
        'lines': [record(1), record(1), record(2)],
      }),
    );
    controller.appendLiveLines({
      'lines': [record(2), record(3), record(3)],
      'next_cursor': 'new',
    });
    expect(controller.liveCursor, 'new');
    expect(controller.lines.map((e) => e.lineNo), [1, 2, 3]);
    expect(controller.projection.rows, hasLength(3));
    controller.retainedLogLineLimit = 2;
    controller.trimToLiveWindow();
    final cursor = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(controller.liveCursor))),
    );
    expect(cursor['direction'], 'live');
    expect(cursor['offset'], 240);
    expect(cursor['line_no'], 3);
  });

  test(
    'reconnect requests next acknowledged cursor over offline loopback',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final seen = <String?>[];
      final done = Completer<void>();
      var cursor = 'initial';
      Uri uri() =>
          Uri.http('127.0.0.1:${server.port}', '/logs', {'cursor': cursor});
      server.listen((req) async {
        seen.add(req.uri.queryParameters['cursor']);
        req.response.headers.contentType = ContentType('text', 'event-stream');
        req.response.write('event: append\ndata: next\n\n');
        await req.response.close();
      });
      final client = ApiSseClient(
        url: uri(),
        reconnectUrl: uri,
        retryDelay: const Duration(milliseconds: 20),
        onEvent: (event) {
          cursor = event.data;
          if (seen.length == 2 && !done.isCompleted) done.complete();
        },
        onStateChanged: (_, __) {},
      );
      try {
        await client.connect();
        await done.future.timeout(const Duration(seconds: 4));
        expect(seen, ['initial', 'next']);
      } finally {
        await client.dispose();
        await server.close(force: true);
      }
    },
  );

  test(
    'multiline error remains visible even if header is on previous page',
    () {
      final line = ScriptLogLine.fromJson({
        ...record(2),
        'text': 'ValueError: invalid value',
        'continued_level': 'ERROR',
        'continued_time': '17:00:01',
      });
      for (final topic in [LogTopic.all, LogTopic.error]) {
        final projection = LogProjection(
          [line],
          LogMode.compact,
          LogFilter(topic: topic, start: '17:00', end: '17:00', task: 'Orochi'),
          {},
        );
        expect(projection.copyLines, [line.text]);
      }
    },
  );

  test(
    'legacy arrival, abnormal actions and repeated failures remain visible',
    () {
      final lines =
          [
                '✅ [1.0s] 到达页面 庭院',
                '[导航] [0.8s] 到达页面 庭院',
                '已到达页面 庭院',
                '[点击耗时] 提交/购买 超时 次数=1',
                '等待失败',
                '等待失败',
                '[点击] I_FIRE',
                '[识别] 数量已恢复',
                '[寄养] 未找到好友',
              ]
              .asMap()
              .entries
              .map((e) => ScriptLogLine.fromJson(record(e.key + 1, e.value)))
              .toList();
      final nav = LogProjection(
        lines,
        LogMode.standard,
        const LogFilter(topic: LogTopic.navigation),
        {},
      );
      expect(nav.rows, hasLength(3));
      final view = LogProjection(
        lines,
        LogMode.compact,
        const LogFilter(hideActions: true),
        {},
      );
      expect(view.rows, hasLength(8));
      expect(view.copyLines.join('\n'), isNot(contains('I_FIRE')));
    },
  );
}
