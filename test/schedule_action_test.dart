import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_nb_net/flutter_net.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/home/models/home_workbench_layout.dart';
import 'package:oasx/modules/home/widgets/active_config_panel.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/service/websocket_service.dart';
import 'package:oasx/utils/schedule_action_trace.dart';

class _LocalScriptService extends ScriptService {
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  Future<void> onClose() async {}
}

class _LocalWebSocketService extends WebSocketService {
  final messages = <String>[];

  @override
  Future<WebSocketClient> connect({
    required String name,
    String? url,
    MessageListener? listener,
    bool force = false,
  }) async {
    return WebSocketClient(name: name, url: 'ws://offline.invalid')
      ..status.value = WsStatus.connected;
  }

  @override
  Future<void> send(String name, String message) async => messages.add(message);
}

class _ScheduleAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  bool accepted = true;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(
        options.path.endsWith('/Script/args')
            ? {
                'optimization': [
                  {
                    'name': 'idle_close_emulator_enable',
                    'value': true,
                    'type': 'boolean',
                  },
                ],
              }
            : accepted,
      ),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late HomeDashboardController controller;
  late ScriptService service;
  late _LocalWebSocketService websocket;
  late _ScheduleAdapter adapter;
  late List<String> logs;
  late void Function(String) previousWriter;

  Map<String, dynamic> schedule({String active = ''}) => {
    'active_task': active,
    'running': {'name': 'Hunt', 'next_run': '2026-10-26 06:00:00'},
    'pending': [
      {'name': 'AreaBoss', 'next_run': '2026-10-26 06:00:00'},
      {'name': 'Pets', 'next_run': '2026-10-26 06:00:00'},
    ],
    'waiting': [],
  };

  setUpAll(() async {
    final directory = Directory.systemTemp.createTempSync('oasx-actions-test-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => directory.path,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          (_) async => 'wifi',
        );
    GetStorage('GetStorage', directory.path);
    await GetStorage.init();
    await GetStorage().write(
      StorageKey.temporaryDirectory.name,
      directory.path,
    );
    ApiClient().setAddress('http://actions.invalid');
  });

  setUp(() {
    Get.testMode = true;
    websocket = _LocalWebSocketService();
    Get.put<WebSocketService>(websocket);
    service = Get.put<ScriptService>(_LocalScriptService());
    service.scriptModelMap['demo'] = ScriptModel('demo')
      ..state.value = ScriptState.inactive;
    service.wsListener(jsonEncode({'schedule': schedule()}), 'demo');
    controller = HomeDashboardController()..activeScriptName.value = 'demo';
    adapter = _ScheduleAdapter();
    NetOptions.instance.dio.httpClientAdapter = adapter;
    logs = [];
    previousWriter = ScheduleActionTrace.write;
    ScheduleActionTrace.write = logs.add;
  });

  tearDown(() {
    ScheduleActionTrace.write = previousWriter;
    Get.reset();
  });

  testWidgets('Only pressing start and receiving schedules never waits a task', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ActiveConfigPanel(
            controller: controller,
            layoutMode: HomeWorkbenchLayoutMode.threePane,
            onChangeTab: (_) async {},
            onOpenTask: (_, __) async {},
            onTogglePower: (name, enable) => controller
                .applySelectionPowerToggle(sourceScript: name, enable: enable),
            onRenameScript: (_) async {},
            onDeleteScript: (_) async {},
            onSetNextRun: (_, __) async {},
            onQuickRun: (name, source) async {
              await controller.quickScheduleTask(
                scriptName: 'demo',
                taskName: name,
                runNow: true,
                actionSource: source,
              );
            },
            onQuickWait: (name, source) async {
              await controller.quickScheduleTask(
                scriptName: 'demo',
                taskName: name,
                runNow: false,
                actionSource: source,
              );
            },
            onBulkQuickRun: () async {},
            onBulkQuickWait: () async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> waitForSwitch() async {
      await tester.pumpAndSettle();
      for (
        var i = 0;
        i < 100 && tester.widget<Switch>(find.byType(Switch)).onChanged == null;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
      await tester.pumpAndSettle();
    }

    await waitForSwitch();
    await tester.tap(find.byIcon(Icons.power_settings_new_rounded));
    await tester.pumpAndSettle();
    expect(websocket.messages, ['start']);
    for (final state in [3, 1]) {
      service.wsListener(jsonEncode({'state': state}), 'demo');
      service.wsListener(
        jsonEncode({'schedule': schedule(active: 'Hunt')}),
        'demo',
      );
      await tester.pumpAndSettle();
    }
    expect(adapter.requests.single.path, '/demo/Script/args');
    expect(adapter.requests.single.method, 'GET');
    adapter.requests.clear();
    expect(
      service.scriptModelMap['demo']!.pendingTaskList.first.taskName.value,
      'AreaBoss',
    );
    expect(
      service.scriptModelMap['demo']!.pendingTaskList.first.nextRun.value,
      '2026-10-26 06:00:00',
    );
    expect(logs.where((line) => line.contains('"action":"start"')).length, 2);
    expect(logs.any((line) => line.contains('wait_now')), isFalse);

    // An intentional wait remains available and carries the actual row origin.
    final row = find.ancestor(
      of: find.text('AreaBoss'),
      matching: find.byType(ActiveConfigPanel),
    );
    // All row action tooltips are in overview order: Hunt, AreaBoss, Pets.
    expect(row, findsOneWidget);
    await tester.tap(find.byTooltip('home_quick_wait').at(1));
    await tester.pumpAndSettle();
    expect(adapter.requests.single.path, '/demo/AreaBoss/sync_next_run');
    expect(
      adapter.requests.single.queryParameters['action_source'],
      'overview',
    );
    expect(tester.takeException(), isNull);

    final toggle = find.byType(Switch);
    expect(toggle, findsOneWidget);
    final flash = find.byIcon(Icons.flash_on_rounded).first;
    expect(tester.getCenter(toggle).dy, tester.getCenter(flash).dy);
    expect(tester.getCenter(toggle).dx, lessThan(tester.getCenter(flash).dx));
    expect(tester.widget<Switch>(toggle).value, isTrue);
    adapter.requests.clear();
    await tester.tap(toggle);
    await waitForSwitch();
    final write = adapter.requests.single;
    expect(write.method, 'PUT');
    expect(
      write.path,
      '/demo/Script/optimization/idle_close_emulator_enable/value',
    );
    expect(write.queryParameters, {'types': 'boolean', 'value': false});
    expect(tester.widget<Switch>(toggle).value, isFalse);
    adapter.accepted = false;
    await tester.tap(toggle);
    await waitForSwitch();
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.byType(SnackBar), findsOneWidget);
  });

  test(
    'Wait and run requests have distinct IDs and correlated result records',
    () async {
      expect(
        await controller.quickScheduleTask(
          scriptName: 'demo',
          taskName: 'AreaBoss',
          runNow: false,
          actionSource: 'catalog',
        ),
        isTrue,
      );
      adapter.accepted = false;
      expect(
        await controller.quickScheduleTask(
          scriptName: 'demo',
          taskName: 'AreaBoss',
          runNow: true,
          actionSource: 'overview',
        ),
        isFalse,
      );
      expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
        'PUT /demo/AreaBoss/sync_next_run',
        'POST /demo/AreaBoss/run_now',
      ]);
      final firstId = adapter.requests.first.queryParameters['action_id'];
      expect(
        firstId,
        isNot(adapter.requests.last.queryParameters['action_id']),
      );
      expect(
        adapter.requests.first.queryParameters['action_source'],
        'catalog',
      );
      expect(logs.where((line) => line.contains('"id":"$firstId"')).length, 2);
      expect(logs.last, contains('"success":false'));
      expect(logs.any((line) => line.contains('target_dt')), isFalse);
    },
  );

  test('Run all sends only run requests marked as bulk actions', () async {
    expect(
      await controller.bulkQuickScheduleTasks(scriptName: 'demo', runNow: true),
      HomeBulkQuickScheduleResult.completed,
    );
    expect(adapter.requests.map((r) => r.path), [
      '/demo/Hunt/run_now',
      '/demo/AreaBoss/run_now',
      '/demo/Pets/run_now',
    ]);
    expect(
      adapter.requests.every(
        (r) => r.queryParameters['action_source'] == 'bulk',
      ),
      isTrue,
    );
  });
}
