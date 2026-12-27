import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/widgets/config_collection_panel.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/service/websocket_service.dart';

class _LocalScriptService extends ScriptService {
  // Avoid backend connections in this local interaction test.
  @override
  // ignore: must_call_super
  Future<void> onInit() async {}

  @override
  Future<void> onClose() async {}
}

class _MemoryDashboardStorage implements HomeDashboardStorage {
  @override
  dynamic read(String key) => null;

  @override
  void write(String key, dynamic value) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ScriptService service;

  setUpAll(() async {
    final directory = await Directory.systemTemp.createTemp('oasx-order-test-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => directory.path,
        );
    GetStorage('GetStorage', directory.path);
    await GetStorage.init();
  });

  setUp(() async {
    Get.testMode = true;
    await GetStorage().erase();
    Get.put(WebSocketService());
    service = Get.put<ScriptService>(_LocalScriptService());
    service.syncScriptOrder(['A', 'B', 'C', 'D']);
  });

  tearDown(() async {
    await GetStorage().save();
    Get.reset();
  });

  test('startup selects the first saved config while models are loading', () {
    service.scriptModelMap.clear();
    service.scriptOrderList.clear();
    GetStorage().write(StorageKey.homeScriptOrder.name, ['日常', '周常']);
    final controller = Get.put(
      HomeDashboardController(storage: _MemoryDashboardStorage()),
    );

    service.syncScriptOrder(['周常', '日常']);

    expect(controller.orderedScripts.map((item) => item.name), ['日常', '周常']);
    expect(controller.activeScriptName.value, '日常');

    controller.setActiveScript('周常');
    service.syncScriptOrder(['周常', '日常', '新配置']);
    expect(controller.activeScriptName.value, '周常');
  });

  test('drag order survives refresh and recreation, new configs append', () {
    service.reorderVisibleScripts(['A', 'B', 'C', 'D'], 0, 4);
    expect(service.scriptOrderList, ['B', 'C', 'D', 'A']);
    expect(GetStorage().read(StorageKey.homeScriptOrder.name), [
      'B',
      'C',
      'D',
      'A',
    ]);
    service.syncScriptOrder(['A', 'B', 'C', 'D', 'E']);
    expect(service.scriptOrderList, ['B', 'C', 'D', 'A', 'E']);
    final recreated = _LocalScriptService();
    recreated.syncScriptOrder(['A', 'B', 'C', 'D', 'E']);
    expect(recreated.scriptOrderList, ['B', 'C', 'D', 'A', 'E']);
  });

  test('filtered drag keeps hidden slots and ignores stale drag snapshots', () {
    service.reorderVisibleScripts(['A', 'C'], 1, 0);
    expect(service.scriptOrderList, ['C', 'B', 'A', 'D']);
    service.reorderVisibleScripts(['A', 'C'], 0, 2);
    expect(service.scriptOrderList, ['C', 'B', 'A', 'D']);
    service.syncScriptOrder(['A', 'B', 'D']);
    expect(service.scriptOrderList, ['B', 'A', 'D']);
  });

  testWidgets('card drag reorders while card and power taps still work', (
    tester,
  ) async {
    final controller = HomeDashboardController(
      storage: _MemoryDashboardStorage(),
    );
    controller.activeScriptName.value = 'C';
    var activated = '';
    var toggled = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 300,
              height: 580,
              child: ConfigCollectionPanel(
                controller: controller,
                fillHeight: true,
                loadingAddScript: false,
                refreshingScripts: false,
                onAddScriptTap: () {},
                onRefreshScriptsTap: () {},
                onActivateScript: (name) async {
                  activated = name;
                },
                onTogglePower: (name, _) async {
                  toggled = name;
                },
                onRenameScript: (_) async {},
                onExportScript: (_) async {},
                onDeleteScript: (_) async {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('A'));
    await tester.pump();
    expect(activated, 'A');
    await tester.tap(find.byIcon(Icons.power_settings_new_rounded).first);
    await tester.pump();
    expect(toggled, 'A');

    final start = tester.getCenter(find.text('A'));
    final end =
        tester.getBottomLeft(find.byKey(const ValueKey('config-order-D'))) +
        const Offset(80, 60);
    final gesture = await tester.startGesture(start);
    await gesture.moveBy(const Offset(0, 10));
    await tester.pump();
    await gesture.moveTo(end);
    await tester.pump(const Duration(milliseconds: 400));
    await gesture.up();
    await tester.pumpAndSettle();
    expect(service.scriptOrderList, ['B', 'C', 'D', 'A']);
    expect(controller.activeScriptName.value, 'C');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
