import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/modules/home/widgets/log_monitor_panel.dart';

void main() {
  for (final size in const [
    Size(456, 550),
    Size(300, 550),
    Size(720, 550),
    Size(360, 250),
  ]) {
    testWidgets(
      'monitor occupies its own full-width area below logs at $size',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Center(
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: const LogMonitorLayout(
                  log: ColoredBox(key: ValueKey('log'), color: Colors.blue),
                  monitor: ColoredBox(
                    key: ValueKey('monitor'),
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ),
        );
        final logs = tester.getRect(find.byKey(const ValueKey('log')));
        final monitor = tester.getRect(find.byKey(const ValueKey('monitor')));
        expect(logs.width, size.width);
        expect(monitor.width, logs.width);
        expect(monitor.left, logs.left);
        expect(monitor.top, logs.bottom + 12);
        final contentHeight = size.height > size.width * 9 / 16 + 132
            ? size.height
            : size.width * 9 / 16 + 132;
        expect(monitor.bottom, logs.top + contentHeight);
        expect(monitor.height, size.width * 9 / 16);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'toggling monitor restores full log height and preserves log state',
    (tester) async {
      final enabled = ValueNotifier(false);
      addTearDown(enabled.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 456,
              height: 550,
              child: ValueListenableBuilder(
                valueListenable: enabled,
                builder: (_, value, _) => LogMonitorLayout(
                  log: const _StickyLog(key: ValueKey('log')),
                  monitor: value
                      ? const ColoredBox(
                          key: ValueKey('monitor'),
                          color: Colors.black,
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
      );
      final state = tester.state(find.byType(_StickyLog));
      expect(tester.getSize(find.byType(_StickyLog)).height, 550);
      enabled.value = true;
      await tester.pump();
      expect(tester.getSize(find.byType(_StickyLog)).height, lessThan(550));
      expect(tester.state(find.byType(_StickyLog)), same(state));
      enabled.value = false;
      await tester.pump();
      expect(find.byKey(const ValueKey('monitor')), findsNothing);
      expect(tester.getSize(find.byType(_StickyLog)).height, 550);
      expect(tester.state(find.byType(_StickyLog)), same(state));
    },
  );

  testWidgets('switching tabs retains the log and video subtree', (
    tester,
  ) async {
    Widget shell(bool show) => MaterialApp(
      home: RetainedLogContent(
        showLog: show,
        log: const _StickyLog(),
        content: const Text('other tab'),
      ),
    );
    await tester.pumpWidget(shell(true));
    final state = tester.state(find.byType(_StickyLog));
    await tester.pumpWidget(shell(false));
    expect(find.byType(_StickyLog), findsNothing);
    expect(
      tester.state(find.byType(_StickyLog, skipOffstage: false)),
      same(state),
    );
    await tester.pumpWidget(shell(true));
    expect(tester.state(find.byType(_StickyLog)), same(state));
  });

  testWidgets(
    'actual aspect ratio changes height without cropping or resetting logs',
    (tester) async {
      final ratio = ValueNotifier(16 / 9);
      addTearDown(ratio.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: 400,
              height: 550,
              child: ValueListenableBuilder<double>(
                valueListenable: ratio,
                builder: (_, value, _) => LogMonitorLayout(
                  aspectRatio: value,
                  log: const _StickyLog(),
                  monitor: const ColoredBox(
                    key: ValueKey('monitor'),
                    color: Colors.black,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final state = tester.state(find.byType(_StickyLog));
      expect(
        tester.getSize(find.byKey(const ValueKey('monitor'))),
        const Size(400, 225),
      );
      ratio.value = 4 / 3;
      await tester.pump();
      expect(
        tester.getSize(find.byKey(const ValueKey('monitor'))),
        const Size(400, 300),
      );
      ratio.value = 9 / 16;
      await tester.pump();
      expect(
        tester.getSize(find.byKey(const ValueKey('monitor'))).height,
        closeTo(400 * 16 / 9, .001),
      );
      expect(tester.state(find.byType(_StickyLog)), same(state));
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -600),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}

class _StickyLog extends StatefulWidget {
  const _StickyLog({super.key});
  @override
  State<_StickyLog> createState() => _StickyLogState();
}

class _StickyLogState extends State<_StickyLog> {
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.blue);
}
