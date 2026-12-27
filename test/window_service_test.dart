import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/modules/common/widgets/exit_confirm_dialog.dart';
import 'package:oasx/service/window_service.dart';
import 'package:oasx/translation/i18n.dart';
import 'package:window_manager/window_manager.dart';

class _MemoryStorage extends Fake implements GetStorage {
  final values = <String, dynamic>{StorageKey.enableWindowState.name: true};

  @override
  GetQueue queue = GetQueue();

  @override
  T? read<T>(String key) => values[key] as T?;

  @override
  Future<void> write(String key, dynamic value) async => values[key] = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const windows = MethodChannel('window_manager');
  const screens = MethodChannel('dev.leanflutter.plugins/screen_retriever');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final key = StorageKey.windowState.name;
  const original = {'x': 100.0, 'y': 80.0, 'width': 840.0, 'height': 560.0};
  const minimizedBounds = {
    'x': -32000.0,
    'y': -32000.0,
    'width': 160.0,
    'height': 28.0,
  };
  late _MemoryStorage storage;
  late WindowService service;
  late Map<String, double> bounds;
  late bool minimized;
  late bool visible;
  final reads = <String>[];
  final placements = <Map>[];

  setUp(() {
    storage = _MemoryStorage();
    service = WindowService(storage: storage)..enableWindowState.value = true;
    bounds = original;
    minimized = false;
    visible = true;
    reads.clear();
    placements.clear();
    messenger.setMockMethodCallHandler(windows, (call) async {
      reads.add(call.method);
      switch (call.method) {
        case 'isMinimized':
          return minimized;
        case 'isVisible':
          return visible;
        case 'isPreventClose':
          return true;
        case 'isMaximized':
        case 'isFullScreen':
          return false;
        case 'getBounds':
          return bounds;
        case 'setBounds':
          final args = call.arguments as Map;
          placements.add(args);
          bounds = {for (final k in original.keys) k: args[k] ?? bounds[k]!};
      }
      return null;
    });
    messenger.setMockMethodCallHandler(screens, (call) async {
      Map<String, dynamic> display(double x) => {
        'id': x.toString(),
        'size': {'width': 1920.0, 'height': 1080.0},
        'visiblePosition': {'dx': x, 'dy': 0.0},
        'visibleSize': {'width': 1920.0, 'height': 1040.0},
        'scaleFactor': windowManager.getDevicePixelRatio(),
      };
      return switch (call.method) {
        'getAllDisplays' => {
          'displays': [display(0), display(-1920)],
        },
        'getPrimaryDisplay' => display(0),
        'getCursorScreenPoint' => {'dx': 20.0, 'dy': 20.0},
        _ => null,
      };
    });
  });

  tearDown(() {
    service.onClose();
    messenger.setMockMethodCallHandler(windows, null);
    messenger.setMockMethodCallHandler(screens, null);
    Get.reset();
  });

  testWidgets('a minimized close preserves the last normal bounds', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        translations: Messages(),
        locale: const Locale('zh', 'CN'),
        home: const SizedBox(),
      ),
    );
    service.onWindowMove();
    await tester.pump();
    expect(jsonDecode(storage.values[key]), original);
    expect(reads.where((name) => name == 'getBounds'), hasLength(1));

    bounds = minimizedBounds;
    minimized = true;
    service.onWindowMinimize();
    reads.clear();
    await tester.pump(const Duration(seconds: 1));
    expect(reads, isEmpty);
    service.onWindowClose();
    await tester.pumpAndSettle();
    expect(find.byType(ExitConfirmDialog), findsOneWidget);
    expect(reads, contains('restore'));
    expect(reads, isNot(contains('getBounds')));
    expect(jsonDecode(storage.values[key]), original);
    final pendingWrite = Completer<void>();
    unawaited(storage.queue.add<void>(() => pendingWrite.future));
    Get.back(
      result: const ExitConfirmResult(
        minimizeToTray: false,
        shutdownOas: false,
        skipConfirm: false,
      ),
    );
    await tester.pumpAndSettle();
    expect(reads, isNot(contains('close')));
    pendingWrite.complete();
    await tester.pump();
    expect(reads, contains('close'));
  });

  testWidgets('a completed resize is saved before immediate minimization', (
    tester,
  ) async {
    service.onWindowResize();
    await tester.pump();
    final resized = {...original, 'width': 980.0};
    bounds = resized;
    service.onWindowResized();
    await tester.pump();
    minimized = true;
    bounds = minimizedBounds;
    service.onWindowMinimize();
    await tester.pump(const Duration(seconds: 1));
    expect(jsonDecode(storage.values[key]), resized);
  });

  testWidgets('a hidden window or a late minimize cannot replace a good save', (
    tester,
  ) async {
    storage.values[key] = jsonEncode(original);
    visible = false;
    bounds = {...original, 'x': 70.0};
    service.onWindowResize();
    await tester.pump();
    expect(jsonDecode(storage.values[key]), original);

    // Simulate a minimize between the native state and bounds queries.
    visible = true;
    bounds = minimizedBounds;
    await tester.pump(const Duration(milliseconds: 600));
    expect(reads, contains('getBounds'));
    expect(jsonDecode(storage.values[key]), original);
  });

  testWidgets(
    'a previously saved minimized position is never applied on startup',
    (tester) async {
      storage.values[key] = jsonEncode({
        ...minimizedBounds,
        'width': 260.0,
        'height': 420.0,
      });
      await service.onInit();
      expect(placements.where((p) => p.containsKey('x')).single['x'], 360.0);
      expect(bounds, {
        'x': 360.0,
        'y': 120.0,
        'width': 1200.0,
        'height': 800.0,
      });
      expect(reads, contains('setPreventClose'));
    },
  );

  test(
    'invalid, disconnected and unreachable positions use the default window',
    () async {
      for (final value in [
        'bad JSON',
        '{}',
        jsonEncode(minimizedBounds),
        jsonEncode({...original, 'x': 2400}),
        jsonEncode({...original, 'y': -500}),
        jsonEncode({...original, 'width': 0}),
      ]) {
        storage.values[key] = value;
        final saved = await service.initWindowState();
        expect(saved, isNull);
        expect(service.buildWindowOptions(saved).center, isTrue);
      }
      expect(placements, isEmpty);
    },
  );

  test('valid negative coordinates on a second monitor are restored', () async {
    storage.values[key] = jsonEncode({...original, 'x': -1500.0, 'y': -8.0});
    final saved = await service.initWindowState();
    final options = service.buildWindowOptions(saved);
    expect(options.center, isFalse);
    expect(options.size, const Size(840, 560));
    expect(placements.single['x'], -1500.0);
    expect(placements.single['y'], -8.0);
  });

  testWidgets('with position memory disabled there is no restore or save', (
    tester,
  ) async {
    service.enableWindowState.value = false;
    storage.values[key] = jsonEncode(original);
    expect(await service.initWindowState(), isNull);
    service.onWindowResize();
    await tester.pump(const Duration(seconds: 1));
    expect(reads, isEmpty);
    expect(jsonDecode(storage.values[key]), original);
  });
}
