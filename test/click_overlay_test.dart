import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/modules/home/widgets/click_overlay.dart';
import 'package:oasx/modules/home/widgets/emulator_monitor.dart';

void main() {
  final event = {
    'x': 1142,
    'y': 645,
    'w': 1280,
    'h': 720,
    'ms': 1860000000000,
    'label': '挑战',
    'match': [1010, 610, 210, 90],
    'rect': [1020, 620, 200, 80],
  };
  Uint8List encode(Map map) => Uint8List.fromList(utf8.encode(jsonEncode(map)));
  test(
    'fragmented click packets, heartbeats and JPEG frames are demultiplexed',
    () async {
      final data = encode(event);
      final packets = Uint8List.fromList([
        128,
        0,
        0,
        data.length,
        ...data,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        3,
        255,
        216,
        1,
      ]);
      final events = <LiveClick>[];
      final frames = await decodeMonitorFrames(
        Stream.fromIterable([
          for (final b in packets) Uint8List.fromList([b]),
        ]),
        onClick: events.add,
      ).toList();
      expect(frames.single, [255, 216, 1]);
      expect(events.single.point, const Offset(1142, 645));
      expect(events.single.bounds[2], const Offset(1220, 700));
      expect(events.single.source, const Size(1280, 720));
      expect(events.single.match, const Rect.fromLTWH(1010, 610, 210, 90));
    },
  );
  test(
    'unknown areas are not synthesized, invalid dimensions and points rejected',
    () {
      final direct = {...event}..remove('rect');
      expect(LiveClick.parse(encode(direct))!.bounds, isEmpty);
      expect(LiveClick.parse(encode({...event, 'w': 0})), isNull);
      expect(LiveClick.parse(encode({...event, 'x': 1280})), isNull);
      expect(
        LiveClick.parse(
          encode({
            ...direct,
            'polygon': [
              [1, 1],
              [2, 5],
              [10, 0],
            ],
          }),
        )!.bounds.length,
        3,
      );
      expect(LiveClick.parse(Uint8List.fromList([216, 12])), isNull);
    },
  );
  testWidgets('click overlay follows letterboxed pixels and individual toggles', (
    tester,
  ) async {
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    for (final range in [true, false]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 640,
              height: 500,
              child: AnnotatedVideo(
                bytes: bytes,
                aspect: 16 / 9,
                events: [LiveClick.parse(encode(event))!],
                range: range,
                dots: !range,
                coords: true,
              ),
            ),
          ),
        ),
      );
      final target = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is ClickPainter,
      );
      expect(tester.getRect(target), const Rect.fromLTWH(0, 70, 640, 360));
      final painter =
          tester.widget<CustomPaint>(target).painter as ClickPainter;
      expect(painter.range, range);
      expect(painter.dots, !range);
      expect(find.textContaining('落点'), range ? findsNothing : findsOneWidget);
    }
  });
}
