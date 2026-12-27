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
import 'package:oasx/modules/args/index.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/translation/i18n.dart';

const interval = '按间隔执行';
const fixed = '按天定时执行';
const cross = '按间隔执行，跨日定时';
const timed = '定时执行';
const idle = '闲时执行';
const manual = '手动执行';
const group = 'scheduler';
const original = '2026-12-15 12:00:00';
const updated = '2026-12-15 17:24:00';

Map<String, dynamic> parameters({bool special = false}) => {
  group: [
    {
      'name': 'enable', 'type': 'boolean', 'value': true,
      // Task power is always shown, including for older visibility metadata.
      'execution_modes': [timed],
    },
    {
      'name': 'execution_mode',
      'type': 'enum',
      'value': timed,
      'enumEnum': [timed, idle, manual],
    },
    {
      'name': 'next_run',
      'type': 'date_time',
      'value': original,
      'plan_reason': '上次成功后间隔 6 小时',
      'execution_modes': [timed],
    },
    {
      'name': 'timing_rule',
      'type': 'enum',
      'value': special ? '任务专用规则' : interval,
      'enumEnum': special ? ['任务专用规则'] : [interval, fixed, cross],
      'execution_modes': [timed],
      if (special) 'rule_hint': '在游戏内读取剩余时间',
    },
    if (!special) ...[
      {
        'name': 'success_interval',
        'type': 'time_delta',
        'value': '00 06:00:00',
        'execution_modes': [timed],
        'timing_rules': [interval, cross],
      },
      {
        'name': 'server_update',
        'type': 'time',
        'value': '09:00:00',
        'execution_modes': [timed],
        'timing_rules': [fixed, cross],
      },
      {
        'name': 'delay_date',
        'type': 'integer',
        'value': 1,
        'minimum': 1,
        'maximum': 31,
        'execution_modes': [timed],
        'timing_rules': [fixed],
      },
    ],
  ],
  'dokan_config': [
    {
      'name': 'weekend_abyss_enable',
      'type': 'boolean',
      'value': false,
      'execution_modes': [timed, idle],
    },
  ],
};

class _Backend implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final failed = <String>{};
  final deferred = <Completer<void>>[];
  bool special = false;
  int previews = 0;
  List<RequestOptions> get saves =>
      requests.where((q) => q.path.endsWith('/apply')).toList();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final path = options.path;
    final preview = path.endsWith('/preview');
    final serial = preview ? ++previews : 0;
    if (preview && deferred.isNotEmpty) await deferred.removeAt(0).future;
    final fail = failed.contains(path);
    final payload = fail
        ? {'detail': '执行时刻超出活动窗口'}
        : path.endsWith('/args')
        ? parameters(special: special)
        : {
            if (!preview) 'saved': true,
            'can_recalculate': !special,
            'next_run': special ? null : (preview ? original : updated),
            'latest': special
                ? null
                : (preview ? '2026-12-15 12:05:00' : updated),
            'reason': preview ? '预览 $serial' : '计划已更新',
          };
    return ResponseBody.fromString(
      jsonEncode(payload),
      fail ? 400 : 200,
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
  late _Backend backend;

  setUpAll(() async {
    final directory = Directory.systemTemp.createTempSync('oasx-planner-');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (_) async => directory.path,
    );
    messenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (_) async => 'wifi',
    );
    GetStorage('GetStorage', directory.path);
    await GetStorage.init();
    await GetStorage().write(
      StorageKey.temporaryDirectory.name,
      directory.path,
    );
    ApiClient().setAddress('http://planner.invalid');
  });

  setUp(() {
    backend = _Backend();
    NetOptions.instance.dio.httpClientAdapter = backend;
    Get.testMode = true;
  });
  tearDown(Get.reset);

  Future<ArgsController> load({ScheduleTargets? targets}) async {
    final c = Get.put(ArgsController());
    await c.loadGroups(
      config: 'demo',
      task: 'Pets',
      stagingMode: true,
      scheduleTargets: targets,
      saveArgumentOverride: (_, _, _, _, _, _) async =>
          fail('The new scheduler must never save individual fields'),
    );
    return c;
  }

  test('one atomic update saves only the active changed fields', () async {
    final c = await load();
    c.stageArgumentChange(
      group,
      'success_interval',
      '02 00:00:00',
      'time_delta',
    );
    c.stageArgumentChange(group, 'timing_rule', fixed, 'enum');
    c.stageArgumentChange(group, 'server_update', '12:30:00', 'time');
    c.stageArgumentChange(group, 'delay_date', '2', 'integer');
    expect(await c.saveDraftChanges(), isTrue);
    expect(backend.saves.single.path, '/demo/Pets/schedule/apply');
    expect(backend.saves.single.method, 'POST');
    expect(backend.saves.single.data, {
      'changes': {
        'timing_rule': fixed,
        'server_update': '12:30:00',
        'delay_date': '2',
      },
      'recalculate': false,
    });
    expect(c.findArgument(group, 'success_interval')!.value, '00 06:00:00');
    expect(c.findArgument(group, 'next_run')!.value, updated);
    expect(c.findArgument(group, 'next_run')!.planReason, '计划已更新');
    expect(c.hasDraftChanges, isFalse);
    c.stageArgumentChange(group, 'enable', false, 'boolean');
    expect(await c.saveDraftChanges(), isTrue);
    expect(backend.saves.last.data['changes'], {'enable': false});
  });

  test('task-specific settings invalidate a pending recalculation', () async {
    final c = await load();
    c.toggleRecalculation();
    expect(c.recalculateSchedule.value, isTrue);
    c.stageArgumentChange(
      'dokan_config',
      'weekend_abyss_enable',
      true,
      'boolean',
    );
    expect(c.hasPendingTimingOptions, isTrue);
    expect(c.recalculateSchedule.value, isFalse);
    c.toggleRecalculation();
    expect(c.recalculateSchedule.value, isFalse);
    expect(backend.saves, isEmpty);
    c.stageArgumentChange(group, 'execution_mode', manual, 'enum');
    expect(await c.saveDraftChanges(), isTrue);
    expect(backend.saves.single.data['changes'], {'execution_mode': manual});
    expect(
      c.findArgument('dokan_config', 'weekend_abyss_enable')!.value,
      isFalse,
    );
    expect(c.hasDraftChanges, isFalse);
  });

  test(
    'manual and idle modes never send dormant dates or recalculate',
    () async {
      final c = await load();
      for (final mode in [manual, idle]) {
        c.toggleRecalculation();
        c.stageArgumentChange(group, 'next_run', updated, 'date_time');
        expect(c.recalculateSchedule.value, isFalse);
        c.stageArgumentChange(group, 'execution_mode', mode, 'enum');
        expect(c.previewsSchedule, isFalse);
        expect(
          c.isArgumentVisible(group, c.findArgument(group, 'enable')!),
          isTrue,
        );
        expect(await c.saveDraftChanges(), isTrue);
        expect(backend.saves.last.data, {
          'changes': {'execution_mode': mode},
          'recalculate': false,
        });
      }
    },
  );

  test(
    'manual next run replaces only one date, cancel makes no request',
    () async {
      final c = await load();
      c.toggleRecalculation();
      expect(c.hasDraftChanges, isTrue);
      await c.discardDraftChanges();
      expect(await c.saveDraftChanges(), isTrue);
      expect(backend.saves, isEmpty);
      c.toggleRecalculation();
      c.stageArgumentChange(group, 'next_run', updated, 'date_time');
      c.toggleRecalculation();
      expect(await c.saveDraftChanges(), isTrue);
      expect(backend.saves.single.data, {
        'changes': {'next_run': updated},
        'recalculate': false,
      });
    },
  );

  test('recalculation retries only the failed linked profile', () async {
    final c = await load(targets: (source, task) async => [source, 'other']);
    c.toggleRecalculation();
    backend.failed.add('/other/Pets/schedule/apply');
    expect(await c.saveDraftChanges(), isFalse);
    expect(c.fieldErrors.values.single, contains('执行时刻超出活动窗口'));
    expect(c.hasDraftChanges, isTrue);
    backend.failed.clear();
    expect(await c.saveDraftChanges(), isTrue);
    expect(backend.saves.map((q) => q.path), [
      '/demo/Pets/schedule/apply',
      '/other/Pets/schedule/apply',
      '/other/Pets/schedule/apply',
    ]);
    for (final request in backend.saves) {
      expect(request.data, {'changes': {}, 'recalculate': true});
    }
    expect(c.hasDraftChanges, isFalse);
  });

  Future<void> mount(WidgetTester tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        translations: Messages(),
        locale: const Locale('zh', 'CN'),
        home: const Scaffold(
          body: Args(
            scriptName: 'demo',
            taskName: 'Pets',
            stagingMode: true,
            groupDraggable: false,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pump();
  }

  testWidgets('time rules filter live fields and discard stale responses', (
    tester,
  ) async {
    final c = (await tester.runAsync(() => load()))!;
    final blocked = Completer<void>();
    backend.deferred.add(blocked);
    await mount(tester);
    expect(find.text('启用'), findsOneWidget);
    expect(find.text('成功后间隔'), findsOneWidget);
    expect(find.text('执行时刻'), findsNothing);
    expect(find.text('上次成功后间隔 6 小时'), findsOneWidget);
    c.stageArgumentChange(group, 'timing_rule', cross, 'enum');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(find.text('跨日执行时刻'), findsOneWidget);
    expect(find.text('每隔几天执行'), findsNothing);
    expect(find.text('预览 2'), findsOneWidget);
    expect(find.text('$original 至 2026-12-15 12:05:00'), findsOneWidget);
    blocked.complete();
    await tester.pumpAndSettle();
    expect(find.text('预览 2'), findsOneWidget);
    expect(find.text('预览 1'), findsNothing);
    final recalc = find.text('重新计算下次执行时间');
    await tester.ensureVisible(recalc);
    await tester.tap(recalc);
    await tester.pump();
    expect(c.recalculateSchedule.value, isTrue);
    expect(find.text('撤销重新计算'), findsOneWidget);
    expect(find.text('保存时将从现在重新计算'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(backend.requests.last.data['recalculate'], isTrue);
    c.stageArgumentChange(group, 'timing_rule', fixed, 'enum');
    await tester.pump();
    expect(find.text('成功后间隔'), findsNothing);
    expect(find.text('每隔几天执行'), findsOneWidget);
    c.stageArgumentChange(group, 'execution_mode', manual, 'enum');
    await tester.pumpAndSettle();
    expect(find.text('启用'), findsOneWidget);
    expect(find.text('定时规则'), findsNothing);
    expect(find.byType(SchedulePreview), findsNothing);
    expect(c.recalculateSchedule.value, isFalse);
    expect(backend.saves, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('task-specific rules remain readable in a narrow panel', (
    tester,
  ) async {
    backend.special = true;
    await tester.runAsync(() => load());
    tester.view.physicalSize = const Size(320, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await mount(tester);
    await tester.pumpAndSettle();
    expect(find.text('任务专用规则'), findsOneWidget);
    expect(find.text('在游戏内读取剩余时间'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
    expect(find.text('重新计算下次执行时间'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('long intervals retain existing days and full precision', (
    tester,
  ) async {
    var value = '120 18:35:46';
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: TimeDeltaPicker(
            value: value,
            onChange: (selection) => value = selection,
          ),
        ),
      ),
    );
    final picker = find.byType(TimeDeltaPicker);
    final state = tester.state<TimeDeltaPickerState>(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(state.choices.first, containsAll(['07', '31', '99', '120']));
    state.onConfirm([], [state.choices.first.indexOf('120'), 19, 40, 59]);
    expect(value, '120 19:40:59');
    expect(tester.takeException(), isNull);
  });
}
