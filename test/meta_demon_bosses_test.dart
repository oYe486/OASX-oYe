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

class _Adapter implements HttpClientAdapter {
  final writes = <RequestOptions>[];
  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.method == 'PUT') writes.add(options);
    return ResponseBody.fromString(jsonEncode(options.method == 'PUT' ? true : {
      'lineup_config': [{
        'name': 'specific_bosses', 'type': 'meta_demon_bosses', 'value': [],
      }],
    }), 200, headers: {Headers.contentTypeHeader: ['application/json']});
  }
  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Adapter adapter;
  setUpAll(() async {
    final dir = Directory.systemTemp.createTempSync('oasx-meta-demon-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => 'wifi');
    GetStorage('GetStorage', dir.path);
    await GetStorage.init();
    await GetStorage().write(StorageKey.temporaryDirectory.name, dir.path);
    ApiClient().setAddress('http://meta.invalid');
  });
  setUp(() {
    Get.testMode = true;
    adapter = _Adapter();
    NetOptions.instance.dio.httpClientAdapter = adapter;
  });
  tearDown(Get.reset);

  Future<ArgsController> mount(WidgetTester tester) async {
    final controller = Get.put(ArgsController());
    await tester.runAsync(() => controller.loadGroups(config: 'demo', task: 'MetaDemon', stagingMode: true));
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold(body: Args(
      scriptName: 'demo', taskName: 'MetaDemon', stagingMode: true, groupDraggable: false,
    ))));
    await tester.pumpAndSettle();
    return controller;
  }

  testWidgets('adds bosses, shows attack count, preserves hidden second setup and deletes', (tester) async {
    final controller = await mount(tester);
    await tester.tap(find.byKey(const ValueKey('add-specific-boss')));
    await tester.pumpAndSettle();
    expect(find.text('第一次进攻'), findsOneWidget);
    expect(find.text('第二次进攻'), findsNothing);
    final name = find.widgetWithText(TextFormField, '鬼王完整名称');
    await tester.enterText(name, '白藏主');
    await tester.pump();
    final count = find.byWidgetPredicate((w) => w is DropdownButtonFormField<int>);
    await tester.ensureVisible(count);
    await tester.tap(count);
    await tester.pumpAndSettle();
    await tester.tap(find.text('两次').last);
    await tester.pumpAndSettle();
    expect(find.text('第二次进攻'), findsOneWidget);
    final lineups = find.widgetWithText(TextFormField, '阵容（分组名,队伍名）');
    await tester.ensureVisible(lineups.last);
    await tester.enterText(lineups.last, '活动,第二队');
    await tester.pump();
    final value = controller.findArgument('lineup_config', 'specific_bosses')!.value as List;
    expect(value.single['second_attack']['lineup'], '活动,第二队');
    expect(value.single['first_attack']['lineup'], '');
    expect(controller.hasDraftChanges, isTrue);
    expect(adapter.writes, isEmpty);
    await tester.ensureVisible(count);
    await tester.tap(count);
    await tester.pumpAndSettle();
    await tester.tap(find.text('一次').last);
    await tester.pumpAndSettle();
    expect(find.text('第二次进攻'), findsNothing);
    expect((controller.findArgument('lineup_config', 'specific_bosses')!.value as List).single['second_attack']['lineup'], '活动,第二队');
    await tester.ensureVisible(find.byTooltip('删除特定鬼王'));
    await tester.tap(find.byTooltip('删除特定鬼王'));
    await tester.pumpAndSettle();
    expect(controller.findArgument('lineup_config', 'specific_bosses')!.value, isEmpty);
    expect(controller.hasDraftChanges, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('draft cancel restores list and save sends one structured JSON value', (tester) async {
    final controller = await mount(tester);
    final boss = MetaDemonBossesEditor.emptyBoss()..['boss_name'] = '白藏主';
    controller.stageArgumentChange('lineup_config', 'specific_bosses', [boss], 'meta_demon_bosses');
    await tester.pumpAndSettle();
    await tester.runAsync(controller.discardDraftChanges);
    await tester.pumpAndSettle();
    expect(controller.findArgument('lineup_config', 'specific_bosses')!.value, isEmpty);
    expect(find.text('第一次进攻'), findsNothing);
    controller.stageArgumentChange('lineup_config', 'specific_bosses', [boss], 'meta_demon_bosses');
    expect(await tester.runAsync(controller.saveDraftChanges), isTrue);
    expect(adapter.writes, hasLength(1));
    expect(adapter.writes.single.queryParameters['types'], 'meta_demon_bosses');
    expect(jsonDecode(adapter.writes.single.queryParameters['value'] as String), [boss]);
    expect(controller.hasDraftChanges, isFalse);
  });

  testWidgets('new boss edited through fields can be saved after clearing name error', (tester) async {
    final controller = await mount(tester);
    await tester.tap(find.byKey(const ValueKey('add-specific-boss')));
    await tester.pumpAndSettle();
    expect(await tester.runAsync(controller.saveDraftChanges), isFalse);
    await tester.enterText(find.widgetWithText(TextFormField, '鬼王完整名称'), '白藏主');
    await tester.pumpAndSettle();
    final lineup = find.widgetWithText(TextFormField, '阵容（分组名,队伍名）');
    await tester.ensureVisible(lineup);
    await tester.enterText(lineup, '群体通用');
    await tester.pumpAndSettle();
    expect(await tester.runAsync(controller.saveDraftChanges), isFalse);
    await tester.pumpAndSettle();
    final error = controller.fieldError('lineup_config', 'specific_bosses')!;
    expect(error, contains('第1项（白藏主）第一次进攻'));
    expect(error, contains('分组名,队伍名'));
    expect(find.text(error), findsOneWidget);
    expect(adapter.writes, isEmpty);
    await tester.enterText(lineup, '活动,专用');
    await tester.pumpAndSettle();
    expect(controller.fieldErrors, isEmpty);
    expect(await tester.runAsync(controller.saveDraftChanges), isTrue);
    expect(adapter.writes, hasLength(1));
    final saved = jsonDecode(adapter.writes.single.queryParameters['value'] as String) as List;
    expect(saved.single['boss_name'], '白藏主');
    expect(saved.single['first_attack']['lineup'], '活动,专用');
  });

  testWidgets('deleting fifth boss and adding it again saves the replacement values', (tester) async {
    final controller = await mount(tester);
    final bosses = List.generate(5, (i) => MetaDemonBossesEditor.emptyBoss()
      ..['boss_name'] = '鬼王$i');
    controller.stageArgumentChange('lineup_config', 'specific_bosses', bosses, 'meta_demon_bosses');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('删除特定鬼王').last);
    await tester.tap(find.byTooltip('删除特定鬼王').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('add-specific-boss')));
    await tester.tap(find.byKey(const ValueKey('add-specific-boss')));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, '鬼王完整名称').last;
    await tester.ensureVisible(name);
    await tester.enterText(name, '夜刀神');
    await tester.pumpAndSettle();
    final lineup = find.widgetWithText(TextFormField, '阵容（分组名,队伍名）').last;
    await tester.ensureVisible(lineup);
    await tester.enterText(lineup, '活动,专用');
    await tester.pumpAndSettle();
    expect(controller.fieldErrors, isEmpty);
    expect(await tester.runAsync(controller.saveDraftChanges), isTrue);
    final saved = jsonDecode(adapter.writes.single.queryParameters['value'] as String) as List;
    expect(saved, hasLength(5));
    expect(saved.last['boss_name'], '夜刀神');
    expect(saved.last['first_attack']['lineup'], '活动,专用');
  });

  test('validates duplicates, count, names and independent attack lineups', () {
    final boss = MetaDemonBossesEditor.emptyBoss();
    expect(MetaDemonBossesEditor.validate([boss]), contains('名称'));
    boss['boss_name'] = '白藏主';
    expect(MetaDemonBossesEditor.validate([boss]), isNull);
    expect(MetaDemonBossesEditor.validate([boss, boss]), contains('重复'));
    boss['attack_count'] = 3;
    expect(MetaDemonBossesEditor.validate([boss]), contains('进攻次数'));
    boss['attack_count'] = 2;
    boss['second_attack']['lineup'] = 'bad';
    expect(MetaDemonBossesEditor.validate([boss]), contains('阵容格式'));
  });

  testWidgets('ally marks are independent per attack and survive save and cancel', (tester) async {
    final controller = await mount(tester);
    final boss = MetaDemonBossesEditor.emptyBoss()
      ..['boss_name'] = '白藏主'
      ..['attack_count'] = 2;
    controller.stageArgumentChange('lineup_config', 'specific_bosses', [boss], 'meta_demon_bosses');
    await tester.pumpAndSettle();
    final enable = find.byKey(const ValueKey('green-enable-0-second_attack'));
    await tester.ensureVisible(enable);
    await tester.tap(enable);
    await tester.pumpAndSettle();
    final position = find.byKey(const ValueKey('green-mark-0-second_attack'));
    await tester.ensureVisible(position);
    await tester.tap(position);
    await tester.pumpAndSettle();
    await tester.tap(find.text('从左第三个').last);
    await tester.pumpAndSettle();
    final value = controller.findArgument('lineup_config', 'specific_bosses')!.value as List;
    expect(value.single['first_attack']['green_enable'], false);
    expect(value.single['second_attack']['green_enable'], true);
    expect(value.single['second_attack']['green_mark'], 'green_left3');
    expect(boss['second_attack']['green_enable'], false);
    await tester.runAsync(controller.discardDraftChanges);
    await tester.pumpAndSettle();
    expect(controller.findArgument('lineup_config', 'specific_bosses')!.value, isEmpty);
    controller.stageArgumentChange('lineup_config', 'specific_bosses', value, 'meta_demon_bosses');
    expect(await tester.runAsync(controller.saveDraftChanges), isTrue);
    final saved = jsonDecode(adapter.writes.single.queryParameters['value'] as String) as List;
    expect(saved.single['second_attack']['green_mark'], 'green_left3');
    expect(saved.single['first_attack']['green_enable'], false);
  });

  test('legacy attacks default to disabled and reject boss target as ally', () {
    final boss = MetaDemonBossesEditor.emptyBoss()..['boss_name'] = '白藏主';
    boss['first_attack'].remove('green_enable');
    boss['first_attack'].remove('green_mark');
    expect(MetaDemonBossesEditor.validate([boss]), isNull);
    boss['second_attack']['green_mark'] = 'green_main';
    expect(MetaDemonBossesEditor.validate([boss]), contains('绿标队友'));
  });

  testWidgets('narrow layout and scaled text do not overflow', (tester) async {
    tester.view.resetPhysicalSize();
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final boss = MetaDemonBossesEditor.emptyBoss()..['boss_name'] = '白藏主';
    await tester.pumpWidget(MaterialApp(home: MediaQuery(
      data: const MediaQueryData(size: Size(360, 900), textScaler: TextScaler.linear(1.5)),
      child: Scaffold(body: SingleChildScrollView(child: MetaDemonBossesEditor(value: [boss], onChanged: (_) {}))),
    )));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
