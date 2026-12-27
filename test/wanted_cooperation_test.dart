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

Map<String, dynamic> field(String value) => {
  'name': 'cooperation_type',
  'type': 'enum',
  'value': value,
  'enumEnum': WantedCooperationSelection.values,
};

class _ArgsAdapter implements HttpClientAdapter {
  String value = 'GoldAndFoodAndSushi';
  final writes = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.method == 'PUT') {
      writes.add(options);
      value = options.queryParameters['value'] as String;
    }
    return ResponseBody.fromString(
      jsonEncode(
        options.method == 'PUT'
            ? true
            : {
                'wanted_quests_config': [field(value)],
              },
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
  test('wanted blacklist reuses the original translation keys', () {
    final labels = Messages().all_cn_translate;
    expect(labels['unwanted_boss_names'], '悬赏黑名单');
    expect(labels['unwanted_boss_name_help'], contains('完整名称'));
    expect(labels.containsKey('wanted_skip_monsters_help'), isFalse);
  });
  late _ArgsAdapter adapter;

  setUpAll(() async {
    final directory = Directory.systemTemp.createTempSync('oasx-wanted-args-');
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
    ApiClient().setAddress('http://wanted.invalid');
  });

  setUp(() {
    Get.testMode = true;
    adapter = _ArgsAdapter();
    NetOptions.instance.dio.httpClientAdapter = adapter;
  });
  tearDown(Get.reset);

  Future<ArgsController> mount(WidgetTester tester, {bool draft = true}) async {
    final controller = Get.put(ArgsController());
    await tester.runAsync(
      () => controller.loadGroups(
        config: 'demo',
        task: 'WantedQuests',
        stagingMode: draft,
      ),
    );
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('zh', 'CN'),
        translations: Messages(),
        home: Scaffold(
          body: Args(
            scriptName: 'demo',
            taskName: 'WantedQuests',
            groupDraggable: false,
            stagingMode: draft,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  Finder choice(String name) =>
      find.byKey(ValueKey('wanted-cooperation-$name'));
  bool checked(WidgetTester tester, String name) =>
      tester.widget<CheckboxListTile>(choice(name)).value!;

  test('all legacy masks preserve their individual reward selections', () {
    for (var mask = 0; mask < 16; mask++) {
      final value = WantedCooperationSelection.values[mask];
      for (final reward in WantedCooperationReward.values) {
        expect(
          WantedCooperationSelection.contains(value, reward),
          (mask & reward.bit) != 0,
          reason: '$value / $reward',
        );
        expect(
          WantedCooperationSelection.toggle(value, reward, true),
          WantedCooperationSelection.values[mask | reward.bit],
        );
        expect(
          WantedCooperationSelection.toggle(value, reward, false),
          WantedCooperationSelection.values[mask & ~reward.bit],
        );
      }
    }
    expect(
      WantedCooperationSelection.toggle(
        'Any',
        WantedCooperationReward.jade,
        false,
      ),
      'GoldAndFoodAndSushi',
    );
  });

  test(
    'unknown values, incomplete options and unrelated enums keep dropdowns',
    () {
      final model = ArgumentModel.fromJson(field('Any'));
      expect(
        WantedCooperationSelection.supports('wanted_quests_config', model),
        isTrue,
      );
      expect(
        WantedCooperationSelection.supports('other_group', model),
        isFalse,
      );
      expect(
        WantedCooperationSelection.supports(
          'wanted_quests_config',
          ArgumentModel.fromJson({...field('Any'), 'name': 'other_enum'}),
        ),
        isFalse,
      );
      expect(
        WantedCooperationSelection.supports(
          'wanted_quests_config',
          ArgumentModel.fromJson(field('FutureValue')),
        ),
        isFalse,
      );
      expect(
        WantedCooperationSelection.supports(
          'wanted_quests_config',
          ArgumentModel.fromJson({
            ...field('Any'),
            'enumEnum': ['Any'],
          }),
        ),
        isFalse,
      );
    },
  );

  testWidgets(
    'loads three checked rewards and saves original enum through API',
    (tester) async {
      final controller = await mount(tester);
      expect(find.byType(CheckboxListTile), findsNWidgets(4));
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(checked(tester, 'gold'), isTrue);
      expect(checked(tester, 'food'), isTrue);
      expect(checked(tester, 'sushi'), isTrue);
      expect(checked(tester, 'jade'), isFalse);
      expect(adapter.writes, isEmpty);
      await tester.tap(choice('jade'));
      await tester.pumpAndSettle();
      expect(
        controller
            .findArgument('wanted_quests_config', 'cooperation_type')!
            .value,
        'Any',
      );
      expect(adapter.writes, isEmpty);
      expect(await tester.runAsync(controller.saveDraftChanges), isTrue);
      expect(adapter.writes.single.method, 'PUT');
      expect(
        adapter.writes.single.path,
        '/demo/WantedQuests/wanted_quests_config/cooperation_type/value',
      );
      expect(adapter.writes.single.queryParameters, {
        'types': 'enum',
        'value': 'Any',
      });
      await tester.runAsync(
        () => controller.loadGroups(
          config: 'demo',
          task: 'WantedQuests',
          stagingMode: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(checked(tester, 'jade'), isTrue);
      expect(controller.hasDraftChanges, isFalse);
    },
  );

  testWidgets(
    'empty selection, select all, and cancel restore original choices',
    (tester) async {
      adapter.value = 'NoInvite';
      final controller = await mount(tester);
      for (final reward in WantedCooperationReward.values) {
        expect(checked(tester, reward.name), isFalse);
        await tester.tap(choice(reward.name));
        await tester.pumpAndSettle();
      }
      expect(
        controller
            .findArgument('wanted_quests_config', 'cooperation_type')!
            .value,
        'Any',
      );
      await controller.discardDraftChanges();
      await tester.pumpAndSettle();
      for (final reward in WantedCooperationReward.values) {
        expect(checked(tester, reward.name), isFalse);
      }
      expect(controller.hasDraftChanges, isFalse);
      expect(adapter.writes, isEmpty);
      for (final reward in WantedCooperationReward.values) {
        await tester.tap(choice(reward.name));
        await tester.pumpAndSettle();
      }
      for (final reward in WantedCooperationReward.values) {
        await tester.tap(choice(reward.name));
        await tester.pumpAndSettle();
      }
      expect(
        controller
            .findArgument('wanted_quests_config', 'cooperation_type')!
            .value,
        'NoInvite',
      );
      expect(controller.hasDraftChanges, isFalse);
    },
  );

  testWidgets('non-draft checkbox changes persist using the enum API', (
    tester,
  ) async {
    await mount(tester, draft: false);
    await tester.tap(choice('gold'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {});
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(adapter.writes.single.queryParameters, {
      'types': 'enum',
      'value': 'FoodAndSushi',
    });
  });

  testWidgets('narrow layout and enlarged text keep all checkboxes usable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await mount(tester);
    expect(find.text('金币'), findsOneWidget);
    expect(find.text('食协'), findsOneWidget);
    expect(find.text('体协'), findsOneWidget);
    expect(find.text('勾协'), findsOneWidget);
    for (final reward in WantedCooperationReward.values) {
      await tester.ensureVisible(choice(reward.name));
      expect(choice(reward.name).hitTestable(), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });
}
