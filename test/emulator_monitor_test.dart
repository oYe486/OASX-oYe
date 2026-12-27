import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/modules/home/widgets/emulator_monitor.dart';

final png = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAABAAAAAJCAIAAAC0SDtlAAAAF0lEQVR4nGNkYPjPQApgIkn1qAZaaQAAxZMBEQ868c8AAAAASUVORK5CYII=',
  ),
);
Widget frame(String name, Stream<Uint8List> Function() load) => MaterialApp(
  home: SizedBox(
    width: 320,
    height: 180,
    child: EmulatorMonitorFrame(
      key: ValueKey(name),
      name: name,
      loadFrames: load,
    ),
  ),
);
void main() {
  testWidgets('resume uses the most recent paused frame on a static screen', (
    tester,
  ) async {
    final frames = StreamController<Uint8List>();
    Widget view(bool paused) => MaterialApp(
      home: EmulatorMonitorFrame(
        name: 'test',
        paused: paused,
        loadFrames: () => frames.stream,
      ),
    );
    await tester.pumpWidget(view(false));
    frames.add(png);
    await tester.pump();
    await tester.pumpWidget(view(true));
    final newer = Uint8List.fromList(png);
    frames.add(newer);
    await tester.pump();
    Uint8List shown() =>
        (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes;
    expect(identical(shown(), png), isTrue);
    await tester.pumpWidget(view(false));
    expect(identical(shown(), newer), isTrue);
    await tester.pumpWidget(const SizedBox());
    expect(frames.hasListener, isFalse);
    unawaited(frames.close());
    await tester.pump();
  });
  test('frame aspect ratio reads PNG and JPEG dimensions safely', () {
    expect(monitorFrameAspectRatio(png), closeTo(16 / 9, .001));
    Uint8List jpeg(int width, int height) => Uint8List.fromList([
      0xff,
      0xd8,
      0xff,
      0xc0,
      0,
      17,
      8,
      height >> 8,
      height & 255,
      width >> 8,
      width & 255,
      ...List.filled(10, 0),
    ]);
    expect(monitorFrameAspectRatio(jpeg(640, 360)), closeTo(16 / 9, .001));
    expect(monitorFrameAspectRatio(jpeg(640, 480)), closeTo(4 / 3, .001));
    expect(monitorFrameAspectRatio(jpeg(360, 640)), closeTo(9 / 16, .001));
    expect(monitorFrameAspectRatio(jpeg(640, 0)), isNull);
    expect(
      monitorFrameAspectRatio(Uint8List.fromList([0xff, 0xd8, 0xff, 0xc0])),
      isNull,
    );
    expect(monitorFrameAspectRatio(Uint8List(0)), isNull);
  });
  testWidgets('empty dispose', (tester) async {
    await tester.pumpWidget(
      frame('one', () => const Stream<Uint8List>.empty()),
    );
    await tester.pumpWidget(const SizedBox());
  });
  test('only running configurations can be selected', () {
    expect(selectMonitorConfiguration([], 'stopped', 'stopped'), isNull);
    expect(selectMonitorConfiguration(['one', 'two'], 'two', null), 'two');
    expect(selectMonitorConfiguration(['one', 'two'], 'one', 'two'), 'two');
    expect(selectMonitorConfiguration(['one'], 'two', 'two'), 'one');
  });
  test('parser handles arbitrary chunks and heartbeats', () async {
    final packets = [0, 0, 0, 0, 0, 0, 0, 3, 1, 2, 3, 0, 0, 0, 1, 4];
    final frames = await decodeMonitorFrames(
      Stream.fromIterable(packets.map((b) => Uint8List.fromList([b]))),
    ).toList();
    expect(frames.map((f) => f.toList()), [
      [1, 2, 3],
      [4],
    ]);
  });
  test(
    'parser drops older frames already buffered in the same chunk',
    () async {
      final chunk = Uint8List.fromList([
        0,
        0,
        0,
        1,
        1,
        0,
        0,
        0,
        1,
        2,
        0,
        0,
        0,
        1,
        3,
      ]);
      final frames = await decodeMonitorFrames(Stream.value(chunk)).toList();
      expect(frames.map((value) => value.toList()), [
        [3],
      ]);
    },
  );
  test('parser rejects oversized and truncated frames', () async {
    for (final packet in [
      [0, 40, 0, 0],
      [0, 0, 0, 3, 1],
      [0],
    ]) {
      await expectLater(
        decodeMonitorFrames(Stream.value(Uint8List.fromList(packet))),
        emitsError(isA<FormatException>()),
      );
    }
  });
  testWidgets(
    'continuous frames use one subscription and disposal cancels it',
    (tester) async {
      var calls = 0;
      var cancelled = false;
      final stream = StreamController<Uint8List>.broadcast(
        onCancel: () {
          cancelled = true;
        },
      );
      await tester.pumpWidget(
        frame('one', () {
          calls++;
          return stream.stream;
        }),
      );

      for (var i = 0; i < 3; i++) {
        stream.add(png);
        await tester.pump();
      }
      expect(find.byType(Image), findsOneWidget);
      expect(calls, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(cancelled, isTrue);

      await stream.close();

      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('switching configurations cancels old stream and clears image', (
    tester,
  ) async {
    var cancelled = false;
    final old = StreamController<Uint8List>.broadcast(
      onCancel: () => cancelled = true,
    );
    final next = StreamController<Uint8List>.broadcast();
    await tester.pumpWidget(frame('old', () => old.stream));
    old.add(png);
    await tester.pump();
    await tester.pumpWidget(frame('new', () => next.stream));
    expect(cancelled, isTrue);
    old.add(png);
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    await old.close();
    await next.close();
  });
  testWidgets('failure clears frame and reconnects after delay', (
    tester,
  ) async {
    final streams = <StreamController<Uint8List>>[];
    await tester.pumpWidget(
      frame('one', () {
        final s = StreamController<Uint8List>.broadcast();
        streams.add(s);
        return s.stream;
      }),
    );
    streams.first.add(png);
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    streams.first.addError(StateError('offline'));
    await tester.pump();
    await tester.pump();
    expect(find.byType(Image), findsNothing);
    expect(find.text('Screen unavailable; retrying'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    expect(streams.length, 2);
    streams.last.add(png);
    await tester.pump();
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    for (final s in streams) {
      await s.close();
    }
  });
  testWidgets('hidden and paused windows keep the video subscription alive', (
    tester,
  ) async {
    var calls = 0;
    var cancelled = 0;
    final stream = StreamController<Uint8List>.broadcast(
      onCancel: () {
        cancelled++;
      },
    );
    await tester.pumpWidget(
      frame('one', () {
        calls++;
        return stream.stream;
      }),
    );
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
      stream.add(Uint8List.fromList(png));
      await tester.pump(const Duration(seconds: 5));
      expect(cancelled, 0);
      expect(calls, 1);
    }
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.byType(Image), findsOneWidget);
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(cancelled, 1);
    await stream.close();
  });
  testWidgets(
    'losing desktop focus keeps displaying frames without reconnecting',
    (tester) async {
      var subscriptions = 0;
      var cancelled = 0;
      final stream = StreamController<Uint8List>.broadcast(
        onCancel: () {
          cancelled++;
        },
      );
      await tester.pumpWidget(
        frame('one', () {
          subscriptions++;
          return stream.stream;
        }),
      );
      stream.add(png);
      await tester.pump();
      expect(find.byType(Image), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        final next = Uint8List.fromList(png);
        stream.add(next);
        await tester.pump();
        await tester.pump();
        expect(find.byType(Image), findsOneWidget);
        expect(
          (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes,
          same(next),
        );
        expect(cancelled, 0);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
      }
      expect(subscriptions, 1);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(cancelled, 1);
      await stream.close();
    },
  );
}
