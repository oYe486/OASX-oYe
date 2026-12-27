import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_nb_net/flutter_net.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:get/get.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/modules/args/index.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/home/models/taskitem_model.dart';
import 'package:oasx/modules/home/widgets/task_catalog_panel.dart';
import 'package:oasx/modules/home/widgets/diagnostic_center.dart';
import 'package:oasx/utils/frontend_incident_io.dart';
import 'package:oasx/modules/log/log_browser_models.dart';
import 'package:oasx/modules/home/widgets/task_status_panel.dart';
import 'package:oasx/modules/home/widgets/task_status_row.dart';
import 'package:oasx/modules/home/widgets/split_scroll_row.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/service/websocket_service.dart';

class _ManualAdapter implements HttpClientAdapter {
  dynamic payload;
  final responses = <String, dynamic>{};
  final requests = <RequestOptions>[];
  bool offline = false;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    lastRequest = options;
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    return ResponseBody.fromString(
      jsonEncode(responses[options.path] ?? payload),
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
  late ApiClient api;
  late _ManualAdapter adapter;

  setUpAll(() async {
    final directory = Directory.systemTemp.createTempSync('oasx-manual-api-');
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
    api = ApiClient();
    api.setAddress('http://manual.invalid');
  });

  setUp(() {
    adapter = _ManualAdapter();
    NetOptions.instance.dio.httpClientAdapter = adapter;
  });

  test(
    'Smart frame quotas reserve the last valid frame and group incidents',
    () {
      for (int n = 4; n <= 100; n++) {
        final counts = cacheAllocation(n);
        expect(counts.reduce((a, b) => a + b), n);
        expect(counts.last, 1);
        expect(counts.every((i) => i > 0), isTrue);
      }
      final list = ScriptErrorLogList.fromJson({
        'items': [
          for (int i = 0; i < 3; i++)
            {
              'id': 'demo_$i',
              'script_name': 'demo',
              'diagnosis': {
                'task': 'Orochi',
                'type': 'Timeout',
                'location': i == 2 ? 'a:3' : 'a:2',
              },
            },
        ],
      });
      expect(groupIncidents(list.items).values.map((g) => g.length), [2, 1]);
    },
  );

  test('Desktop error capture stores only type and safe frames', () async {
    final temp = await Directory.systemTemp.createTemp('oasx-frontend-report-');
    addTearDown(() => temp.delete(recursive: true));
    await File('${temp.path}/server.py').create();
    await Directory('${temp.path}/module/server').create(recursive: true);
    await writeFrontendReport(
      temp.path,
      StateError('secret=abcdef'),
      StackTrace.fromString('package:oasx/main.dart:8'),
    );
    final folder = Directory('${temp.path}/log/error').listSync().single;
    final text = await File('${folder.path}/log.txt').readAsString();
    expect(text, contains('main.dart:8'));
    expect(text, isNot(contains('abcdef')));
  });

  test('Run now sends an explicit POST with no schedule mutation', () async {
    adapter.payload = true;
    expect(await api.runScriptTaskNow('demo', 'Orochi'), isTrue);
    expect(adapter.lastRequest!.method, 'POST');
    expect(adapter.lastRequest!.path, '/demo/Orochi/run_now');
    expect(adapter.lastRequest!.queryParameters['action_source'], 'api');
    expect(adapter.lastRequest!.queryParameters['action_id'], isNotEmpty);
    expect(
      adapter.lastRequest!.queryParameters.containsKey('target_dt'),
      isFalse,
    );
    expect(adapter.lastRequest!.data, isNull);
  });

  test('Rejected run is reported as failure', () async {
    adapter.payload = false;
    expect(await api.runScriptTaskNow('demo', 'Orochi'), isFalse);
  });

  test('Manual tasks stay enabled and join bulk quick actions', () {
    final c = HomeDashboardController();
    final model = ScriptModel('demo');
    model.manualTaskList.add({'name': 'Orochi', 'status': '等待手动执行'});
    expect(c.enabledTaskNamesFor(model), contains('Orochi'));
    expect(c.quickSchedulableTaskNamesFor(model), ['Orochi']);
    expect(
      c.quickSchedulableTaskNamesFor(model, includeManual: false),
      isEmpty,
    );
  });

  testWidgets(
    'Config pages have no scheduling actions and preserve recovery paths',
    (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      // flutter_nb_net decodes even mock responses in a separate isolate.
      Future<void> settleRequest() async {
        await tester.pump();
        for (
          var i = 0;
          i < 100 &&
              find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump(const Duration(milliseconds: 10));
        }
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await tester.pumpAndSettle();
      }

      final args = Get.put(ArgsController());
      final controller = HomeDashboardController();
      adapter.payload = {
        'Config': ['Script', 'Restart', 'GlobalGame'],
        'Daily Task': ['Orochi'],
      };
      await tester.pumpWidget(
        GetMaterialApp(
          home: Scaffold(
            body: TaskCatalogPanel(
              controller: controller,
              scriptModel: ScriptModel('demo'),
              onOpenTask: (name) async =>
                  controller.activeTaskName.value = name,
              onQuickRun: (_) async {},
              onQuickWait: (_) async {},
            ),
          ),
        ),
      );
      await settleRequest();
      await tester.tap(find.text('Config'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.tune_rounded), findsNWidgets(6));
      for (final name in SettingsLayout.pages.keys) {
        expect(find.text(name), findsOneWidget);
        expect(supportsTaskScheduling(name), isFalse);
      }
      expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsNothing);
      expect(find.byIcon(Icons.flash_on_rounded), findsNothing);
      expect(find.byTooltip(I18n.homeQuickWait.tr), findsNothing);
      await tester.tap(find.text('Daily Task'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsOneWidget);
      expect(find.byIcon(Icons.flash_on_rounded), findsOneWidget);
      expect(find.byTooltip(I18n.homeQuickWait.tr), findsOneWidget);

      adapter.responses['/demo/Script/args'] = {
        'error': [
          {'name': 'notify_enable', 'type': 'boolean', 'value': false},
        ],
      };
      adapter.responses['/demo/GlobalGame/args'] = {
        'ocr': [
          {'name': 'save_ocr_log', 'type': 'boolean', 'value': false},
        ],
      };
      adapter.responses['/demo/Restart/args'] = {
        'restart_config': [
          {'name': 'error_restart', 'type': 'boolean', 'value': false},
          {
            'name': 'error_restart_limit',
            'type': 'integer',
            'minimum': 0,
            'value': 3,
          },
        ],
        'login_character_config': [
          {'name': 'character', 'type': 'string', 'value': 'demo'},
        ],
      };
      await tester.enterText(find.byType(TextField), 'error_restart_limit');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
      await tester.tap(find.byIcon(Icons.tune_rounded));
      await settleRequest();
      expect(
        adapter.requests.map((r) => r.path),
        unorderedEquals([
          '/script_menu',
          '/demo/Script/args',
          '/demo/Restart/args',
          '/demo/GlobalGame/args',
        ]),
      );
      expect(find.text('error_restart_limit'), findsOneWidget);
      expect(find.text('character'), findsNothing);
      expect(find.text('notify_enable'), findsOneWidget);
      expect(find.text('save_ocr_log'), findsOneWidget);
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(args.isFieldDirty('settings_errors', 'error_restart'), isTrue);
      adapter.payload = true;
      expect(await tester.runAsync(args.saveDraftChanges), isTrue);
      expect(adapter.lastRequest!.method, 'PUT');
      expect(
        adapter.lastRequest!.path,
        '/demo/Restart/restart_config/error_restart/value',
      );
      expect(adapter.lastRequest!.queryParameters['value'].toString(), 'true');
      args.stageArgumentChange(
        'settings_logging',
        'save_ocr_log',
        true,
        'boolean',
      );
      args.stageArgumentChange(
        'settings_notifications',
        'notify_enable',
        true,
        'boolean',
      );
      expect(await tester.runAsync(args.saveDraftChanges), isTrue);
      expect(adapter.requests.skip(5).map((r) => r.path), [
        '/demo/GlobalGame/ocr/save_ocr_log/value',
        '/demo/Script/error/notify_enable/value',
      ]);
      await tester.tap(find.byIcon(Icons.import_export_rounded));
      await tester.pumpAndSettle();
      expect(find.text('settings_transfer_scope'), findsOneWidget);
      expect(find.byIcon(Icons.file_download_outlined), findsNWidgets(3));
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();
    },
  );

  test(
    'Device login retains field origins and drag copies only the selected section',
    () async {
      adapter.payload = true;
      adapter.responses['/demo/Script/args'] = {
        'device': [
          {'name': 'serial', 'type': 'string', 'value': 'auto'},
          {'name': 'package_name', 'type': 'string', 'value': 'auto'},
          {'name': 'low_spec_mode', 'type': 'boolean', 'value': false},
        ],
      };
      adapter.responses['/demo/Restart/args'] = {
        'login_character_config': [
          {'name': 'character', 'type': 'string', 'value': 'original'},
        ],
      };
      final args = ArgsController();
      await args.loadGroups(
        config: 'demo',
        task: 'settings_device',
        stagingMode: true,
      );
      expect(args.groupsName.value, ['settings_connection', 'settings_login']);
      args.stageArgumentChange(
        'settings_login',
        'character',
        'edited',
        'string',
      );
      await args.discardDraftChanges();
      expect(
        args.findArgument('settings_login', 'character')!.value,
        'original',
      );
      expect(await args.saveDraftChanges(), isTrue);
      expect(adapter.requests.length, 2);
      args.stageArgumentChange(
        'settings_login',
        'character',
        'edited',
        'string',
      );
      expect(await args.saveDraftChanges(), isTrue);
      expect(
        adapter.lastRequest!.path,
        '/demo/Restart/login_character_config/character/value',
      );
      adapter.requests.clear();
      expect(
        await SettingsLayout.copy(
          from: 'demo',
          to: 'second',
          page: 'settings_device',
          section: 'settings_login',
        ),
        isTrue,
      );
      final writes = adapter.requests.where((r) => r.method == 'PUT');
      expect(writes.map((r) => r.path), [
        '/second/Script/device/package_name/value',
        '/config/task/group/copy',
      ]);
      expect(writes.last.queryParameters['task_name'], 'Restart');
      expect(
        writes.last.queryParameters['group_name'],
        'login_character_config',
      );
    },
  );

  testWidgets('Active recovery is visible without quick or bulk scheduling', (
    tester,
  ) async {
    final controller = HomeDashboardController();
    final model = ScriptModel('demo');
    model.runningTask.value = TaskItemModel(
      'demo',
      'Restart',
      '2026-10-20 12:00:00',
    );
    model.actualRunningTaskName.value = 'Restart';
    expect(controller.canQuickScheduleTask(model, 'Restart'), isFalse);
    expect(controller.quickSchedulableTaskNamesFor(model), isEmpty);
    expect(controller.enabledTaskNamesFor(model), isEmpty);
    for (final runNow in [true, false]) {
      expect(
        await controller.quickScheduleTask(
          scriptName: 'demo',
          taskName: 'Restart',
          runNow: runNow,
        ),
        isFalse,
      );
    }
    expect(
      await controller.updateTaskNextRun(
        scriptName: 'demo',
        taskName: 'Restart',
        nextRun: '2026-10-20 12:30:00',
      ),
      isFalse,
    );
    expect(
      await controller.toggleTaskEnabled(
        scriptName: 'demo',
        taskName: 'Restart',
        enable: true,
      ),
      isFalse,
    );
    expect(adapter.lastRequest, isNull);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TaskStatusPanel(
            controller: controller,
            scriptModel: model,
            canQuickScheduleTask: (_) => true,
            onSetNextRun: (_, __) async {},
            onQuickRun: (_) async {},
            onQuickWait: (_) async {},
            onEditTask: (_) async {},
          ),
        ),
      ),
    );
    expect(find.text('Restart'), findsOneWidget);
    expect(find.byIcon(Icons.tune_rounded), findsOneWidget);
    expect(find.byIcon(Icons.flash_on_rounded), findsNothing);
    expect(find.byTooltip(I18n.homeQuickWait.tr), findsNothing);
  });

  testWidgets(
    'Long idle status stays above the scrollbar at narrow widths and text scales',
    (tester) async {
      final c = HomeDashboardController();
      final model = ScriptModel('demo');
      const status = '每周目标 · 已完成 0 次 · 累计 0 分钟';
      model.idleTaskList.add({
        'name': 'SixRealms',
        'status': '目标完成',
        'goal': '每周目标',
        'count': 0,
        'seconds': 0,
      });
      for (final width in [402.0, 300.0]) {
        for (final scale in [1.0, 1.5, 2.0]) {
          await tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(textScaler: TextScaler.linear(scale)),
                child: Scaffold(
                  body: SizedBox(
                    width: width,
                    child: TaskStatusPanel(
                      controller: c,
                      scriptModel: model,
                      canQuickScheduleTask: (_) => false,
                      onSetNextRun: (_, __) async {},
                      onQuickRun: (_) async {},
                      onQuickWait: (_) async {},
                      onEditTask: (_) async {},
                    ),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final row = find.byType(TaskStatusRow);
          final scroll = find.descendant(
            of: row,
            matching: find.byType(SingleChildScrollView),
          );
          final statusRect = tester.getRect(find.text(status));
          final titleRect = tester.getRect(find.text('SixRealms'));
          final summaryRect = tester.getRect(find.text('闲时执行 · 目标完成'));
          expect(summaryRect.left - titleRect.right, closeTo(12, 0.01));
          expect(summaryRect.overlaps(titleRect), isFalse);
          expect(summaryRect.top, lessThan(titleRect.bottom));
          expect(statusRect.top, greaterThanOrEqualTo(summaryRect.bottom));
          final theme = Theme.of(tester.element(find.text(status)));
          expect(
            tester.widget<Text>(find.text('闲时执行 · 目标完成')).style,
            theme.textTheme.labelMedium,
          );
          expect(
            tester.widget<Text>(find.text(status)).style,
            theme.textTheme.labelMedium,
          );
          final viewport = tester.getRect(find.byType(SplitScrollRow));
          expect(statusRect.bottom, lessThanOrEqualTo(viewport.bottom - 8));
          expect(tester.widget<Text>(find.text(status)).maxLines, 1);
          final scrollable = tester.state<ScrollableState>(
            find.descendant(of: scroll, matching: find.byType(Scrollable)),
          );
          expect(scrollable.position.maxScrollExtent, greaterThan(0));
          scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
          await tester.pumpAndSettle();
          final editButton = tester.getRect(find.byIcon(Icons.tune_rounded));
          expect(
            tester.getRect(find.text(status)).right,
            lessThanOrEqualTo(editButton.left - 80),
          );
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

  testWidgets(
    'Waiting an unstarted Dokan does not show it running or expose idle poll time',
    (tester) async {
      final c = HomeDashboardController();
      final model = ScriptModel('demo');
      model.state.value = ScriptState.running;
      model.actualRunningTaskName.value = '';
      model.manualTaskList.add({'name': 'Dokan', 'status': '等待执行'});
      model.immediateTaskList.add({'name': 'Dokan'});
      model.runningTask.value = TaskItemModel(
        'demo',
        'Dokan',
        '2026-10-19 14:33:28',
      );
      model.pendingTaskList.add(
        TaskItemModel('demo', 'Chess', '2026-10-19 14:33:28'),
      );
      model.idleTaskList.add({
        'name': 'Chess',
        'status': '等待闲时',
        'goal': '每日',
        'count': 3,
        'seconds': 60,
      });
      String? waitedTask;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskStatusPanel(
              controller: c,
              scriptModel: model,
              canQuickScheduleTask: (name) =>
                  c.canQuickScheduleTask(model, name),
              onSetNextRun: (_, __) async {},
              onQuickRun: (_) async {},
              onQuickWait: (name) async {
                waitedTask = name;
                model.immediateTaskList.clear();
                model.manualTaskList.assignAll([
                  {'name': 'Dokan', 'status': '等待手动执行'},
                ]);
                model.runningTask.value = TaskItemModel.empty();
                model.pendingTaskList.assignAll([
                  TaskItemModel('demo', 'Chess', '2026-10-19 14:33:40'),
                ]);
              },
              onEditTask: (_) async {},
            ),
          ),
        ),
      );
      expect(find.text('手动执行中'), findsNothing);
      expect(find.text('2026-10-19 14:33:28'), findsNothing);
      expect(find.text('每日 · 已完成 3 次 · 累计 1 分钟'), findsOneWidget);
      await tester.tap(find.byTooltip(I18n.homeQuickWait.tr).first);
      await tester.pumpAndSettle();
      expect(waitedTask, 'Dokan');
      expect(find.text('手动执行 · 等待手动执行'), findsOneWidget);
      expect(find.text('手动执行中'), findsNothing);
      expect(find.text('2026-10-19 14:33:40'), findsNothing);
      expect(find.text('每日 · 已完成 3 次 · 累计 1 分钟'), findsOneWidget);
    },
  );

  testWidgets(
    'Switching mode keeps manual task visible and Run now available',
    (tester) async {
      final c = HomeDashboardController();
      final model = ScriptModel('demo');
      var clicks = 0;
      var waitClicks = 0;
      model.waitingTaskList.add(
        TaskItemModel('demo', 'Orochi', '2026-10-20 12:00:00'),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: TaskStatusPanel(
              controller: c,
              scriptModel: model,
              canQuickScheduleTask: (name) =>
                  c.canQuickScheduleTask(model, name),
              onSetNextRun: (_, __) async {},
              onQuickRun: (_) async {
                clicks++;
              },
              onQuickWait: (_) async {
                waitClicks++;
              },
              onEditTask: (_) async {},
            ),
          ),
        ),
      );
      expect(find.text('Orochi'), findsOneWidget);
      model.waitingTaskList.clear();
      model.manualTaskList.add({'name': 'Orochi', 'status': '等待手动执行'});
      await tester.pumpAndSettle();
      expect(find.text('Orochi'), findsOneWidget);
      expect(find.text('手动执行 · 等待手动执行'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.flash_on_rounded));
      expect(clicks, 1);
      expect(find.byTooltip(I18n.homeQuickWait.tr), findsOneWidget);
      await tester.tap(find.byTooltip(I18n.homeQuickWait.tr));
      expect(waitClicks, 1);

      // The backend's next candidate may still be waiting to start. It must
      // remain cancellable even while the configuration itself is running.
      model.state.value = ScriptState.running;
      model.actualRunningTaskName.value = '';
      model.runningTask.value = TaskItemModel(
        'demo',
        'Orochi',
        '2026-10-19 12:00:00',
      );
      model.immediateTaskList.add({'name': 'Orochi'});
      await tester.pumpAndSettle();
      expect(c.canQuickScheduleTask(model, 'Orochi'), isTrue);
      await tester.tap(find.byTooltip(I18n.homeQuickWait.tr));
      expect(waitClicks, 2);

      model.state.value = ScriptState.running;
      model.runningTask.value = TaskItemModel(
        'demo',
        'Pets',
        '2026-10-19 12:00:00',
      );
      model.actualRunningTaskName.value = 'Pets';
      model.pendingTaskList.add(
        TaskItemModel('demo', 'Orochi', '2026-10-19 12:00:00'),
      );
      model.immediateTaskList.add({'name': 'Orochi'});
      await tester.pumpAndSettle();
      expect(find.text('Pets'), findsOneWidget);
      expect(find.text('Orochi'), findsOneWidget);
      expect(find.text('立即执行 · 等待奖励结算后优先执行'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.flash_on_rounded).last);
      expect(clicks, 2);
      await tester.tap(find.byTooltip(I18n.homeQuickWait.tr).last);
      expect(waitClicks, 3);
      model.suspendedTaskList.add({
        'name': 'RyouToppa',
        'status': '已暂停，等待手动任务完成',
        'count': 7,
      });
      model.pendingTaskList.add(
        TaskItemModel('demo', 'RyouToppa', '2026-10-19 12:00:00'),
      );
      await tester.pumpAndSettle();
      expect(find.text('RyouToppa'), findsOneWidget);
      expect(find.text('已暂停，等待手动任务完成 · 已执行 7 次'), findsOneWidget);
      expect(c.canQuickScheduleTask(model, 'RyouToppa'), isFalse);
      // Exercise real websocket parsing as well as direct model rendering:
      // repeated server refreshes must keep one queued raid while Dokan runs.
      Get.put(WebSocketService());
      final service = ScriptService();
      service.addScriptModel(model);
      final suspendedSchedule = {
        'active_task': 'Dokan',
        'running': {'name': 'Dokan', 'next_run': '2026-10-19 12:01:00'},
        'pending': [
          {'name': 'RyouToppa', 'next_run': '2026-10-19 12:00:00'},
        ],
        'waiting': [],
        'manual': [
          {'name': 'Dokan', 'status': '等待手动执行'},
        ],
        'suspended': [
          {
            'name': 'RyouToppa',
            'next_run': '2026-10-19 12:00:00',
            'status': '已暂停，等待手动任务完成',
            'count': 7,
          },
        ],
      };
      for (var i = 0; i < 3; i++) {
        service.wsListener(jsonEncode({'schedule': suspendedSchedule}), 'demo');
        await tester.pumpAndSettle();
        expect(find.text('Dokan'), findsOneWidget);
        expect(find.text('RyouToppa'), findsOneWidget);
        expect(find.text('已暂停，等待手动任务完成 · 已执行 7 次'), findsOneWidget);
      }
      service.wsListener(
        jsonEncode({
          'schedule': {
            'active_task': 'RyouToppa',
            'running': {'name': 'RyouToppa', 'next_run': '2026-10-19 12:00:00'},
            'pending': [],
            'waiting': [],
            'suspended': [],
          },
        }),
        'demo',
      );
      await tester.pumpAndSettle();
      expect(find.text('RyouToppa'), findsOneWidget);
      expect(find.text('已暂停，等待手动任务完成 · 已执行 7 次'), findsNothing);
      service.wsListener(jsonEncode({'state': 2, 'error': '任务进程启动失败'}), 'demo');
      expect(model.state.value, ScriptState.warning);
      expect(model.suspendedTaskList, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );
}
