import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:oasx/api/sse_client.dart';
import 'package:oasx/modules/home/widgets/log_center_panel.dart';
import 'package:oasx/modules/log/log_browser_models.dart';
import 'package:oasx/modules/log/log_projection.dart';
import 'package:oasx/modules/log/script_log_browser_controller.dart';

ScriptLogLine logLine(
  int n,
  String text, {
  String task = 'Orochi',
  String level = 'INFO',
  String time = '23:59:01',
  bool truncated = false,
}) => ScriptLogLine.fromJson({
  'file_name': '2026-12-21_demo.txt',
  'line_no': n,
  'offset': n * 80,
  'byte_length': 80,
  'text': '12-21 $time.00$n |     $level | $text',
  'detail': '2026-12-21 $time.00$n | script.py:123 | $level | $text',
  'task': task,
  'line_truncated': truncated,
});

void main() {
  final waits = [logLine(1, '[道馆] 正在集结'), logLine(2, '[道馆] 正在集结')];
  test('folding preserves copy and exact timestamps on expansion', () {
    final view = LogProjection(
      waits,
      LogMode.standard,
      const LogFilter(),
      {},
      today: DateTime(2026, 12, 21),
    );
    expect(view.rows.single.label, '23:59:01 | INFO | [道馆] 正在集结');
    expect(view.copyLines, waits.map((line) => line.text));
    final open = LogProjection(waits, LogMode.standard, const LogFilter(), {
      view.rows.single.key,
    });
    expect(open.rows.map((row) => row.label), view.copyLines);
    final raw = LogProjection(
      waits,
      LogMode.diagnostic,
      const LogFilter(query: 'SCRIPT.PY'),
      {},
    );
    expect(raw.rows, hasLength(2));
    expect(raw.copyLines.first, waits.first.detail);
  });
  test(
    'warnings, actions, submissions, truncation and task boundaries stay separate',
    () {
      final lines = [
        for (final level in ['WARNING', 'ERROR', 'CRITICAL'])
          for (final n in [1, 2]) logLine(n, '等待确认', level: level),
        for (final msg in ['等待购买回执', '[点击] START', '等待邀请', '[导航重试] 补点'])
          for (final n in [3, 4]) logLine(n, msg),
        logLine(5, '等待确认', truncated: true),
        logLine(6, '等待确认'),
        logLine(7, '等待确认', task: 'Duel'),
      ];
      expect(
        LogProjection(lines, LogMode.standard, const LogFilter(), {}).rows,
        hasLength(lines.length),
      );
      expect(
        LogProjection(
          lines,
          LogMode.compact,
          const LogFilter(topic: LogTopic.error),
          {},
        ).rows,
        hasLength(4),
      );
    },
  );
  test(
    'midnight, confirmed task and keyword filters intersect without guessing',
    () {
      final lines = [
        logLine(1, '[路径] A'),
        logLine(2, '[页面切换] a', time: '00:01:59'),
        logLine(3, '[路径] A', time: '00:02:00'),
        logLine(4, '[路径] A', task: ''),
        logLine(5, '[点击] A'),
        logLine(6, '[路径] B'),
      ];
      const filter = LogFilter(
        start: '23:59',
        end: '00:01',
        topic: LogTopic.navigation,
        query: 'A',
        task: LogFilter.current,
      );
      expect(LogProjection(lines, LogMode.standard, filter, {}).rows, isEmpty);
      expect(
        LogProjection(
          lines,
          LogMode.compact,
          filter,
          {},
          activeTask: 'Orochi',
        ).rows,
        hasLength(2),
      );
    },
  );
  test('legacy backend and compact view', () {
    final old = ScriptLogLine.fromJson({'text': 'legacy'});
    expect(
      LogProjection(
        [old],
        LogMode.diagnostic,
        const LogFilter(),
        {},
      ).rows.single.label,
      'legacy',
    );
    final lines = [
      logLine(1, '[点击] START'),
      logLine(2, '[调度] 开始执行'),
      logLine(3, '未知', level: 'WARNING'),
    ];
    expect(
      LogProjection(lines, LogMode.compact, const LogFilter(), {}).rows,
      hasLength(2),
    );
    expect(
      LogProjection(
        lines,
        LogMode.compact,
        const LogFilter(query: 'start'),
        {},
      ).rows,
      hasLength(1),
    );
  });
  test('hidden actions separate waits and warnings survive action hiding', () {
    final lines = [
      waits.first,
      logLine(3, '[点击] START'),
      waits.last,
      logLine(4, '[点击] 未确认', level: 'WARNING'),
    ];
    final view = LogProjection(
      lines,
      LogMode.standard,
      const LogFilter(hideActions: true),
      {},
    );
    expect(view.rows, hasLength(3));
    expect(view.copyLines.last, contains('未确认'));
    expect(const LogFilter(start: '10:00').includesTime('10:00:00'), isTrue);
    expect(const LogFilter(end: '11:59').includesTime('12:00:00'), isFalse);
    expect(const LogFilter(end: '11:59').includesTime(''), isFalse);
  });

  testWidgets('log panel expands, searches, clears and changes mode offline', (
    tester,
  ) async {
    addTearDown(Get.reset);
    final controller = Get.put(
      ScriptLogBrowserController(scriptName: 'demo'),
      tag: 'demo',
      permanent: true,
    );
    controller.lines.addAll(waits);
    controller.streamClient = ApiSseClient(
      url: Uri.parse('http://127.0.0.1'),
      onEvent: (_) {},
      onStateChanged: (_, __) {},
    );
    await tester.pumpWidget(
      const GetMaterialApp(
        home: Scaffold(body: LogCenterPanel(scriptName: 'demo')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('×2'));
    await tester.pumpAndSettle();
    expect(find.text('收起'), findsOneWidget);
    await tester.tap(find.byTooltip('筛选与显示模式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('诊断'));
    await tester.enterText(find.byType(TextFormField).first, 'missing');
    await tester.tap(find.text('应用'));
    await tester.pumpAndSettle();
    expect(find.text('已加载的日志中没有匹配项'), findsOneWidget);
    await tester.tap(find.byTooltip('清除筛选'));
    await tester.pumpAndSettle();
    expect(controller.infoLogText, waits.map((line) => line.detail).join('\n'));
    expect(find.text('×2'), findsNothing);
  });

  test('only identical consecutive idle schedules are grouped', () {
    const idle = '[空闲] 下次计划 2026-12-28 08:32:20';
    final lines = [
      logLine(1, idle),
      logLine(2, idle, time: '23:59:30'),
      logLine(3, idle, level: 'WARNING'),
      logLine(4, idle),
      logLine(5, '[空闲] 下次计划 2026-12-28 08:35:00'),
    ];
    final projection = LogProjection(
      lines,
      LogMode.standard,
      const LogFilter(),
      {},
    );
    expect(projection.rows, hasLength(4));
    expect(projection.rows.first.extra.single.line, lines[1]);
    expect(projection.copyLines, lines.map((e) => e.text));
  });

  testWidgets('live log details, filter and pause follow in a narrow pane', (
    tester,
  ) async {
    addTearDown(Get.reset);
    final controller = Get.put(
      ScriptLogBrowserController(scriptName: 'live'),
      tag: 'live',
      permanent: true,
    );
    controller.lines.addAll(waits);
    controller.streamClient = ApiSseClient(
      url: Uri.parse('http://127.0.0.1'),
      onEvent: (_) {},
      onStateChanged: (_, __) {},
    );
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 280,
            height: 250,
            child: LogCenterPanel(
              scriptName: 'live',
              compact: true,
              expand: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('×2'));
    await tester.pumpAndSettle();
    for (final line in waits) {
      expect(find.textContaining(line.text), findsOneWidget);
    }
    Navigator.pop(tester.element(find.byType(LogCenterCopyDialog)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('暂停日志显示'));
    await tester.pumpAndSettle();
    controller.lines.add(logLine(3, '服务出错', level: 'ERROR'));
    await tester.pumpAndSettle();
    expect(find.text('服务出错'), findsNothing);
    await tester.tap(find.text('已暂停 · 回到最新'));
    await tester.pumpAndSettle();
    expect(find.text('服务出错'), findsOneWidget);
    await tester.tap(find.byTooltip('过滤日志'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('错误').last);
    await tester.pumpAndSettle();
    expect(find.text('×2'), findsNothing);
    expect(find.text('服务出错'), findsOneWidget);
  });
}
