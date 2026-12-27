import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/index.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/settings/system_card.dart';
import 'package:oasx/service/app_update_service.dart';
import 'package:oasx/service/script_service.dart';

class _Scripts extends GetxService implements ScriptService {
  @override
  Future<void> onInit() async => super.onInit();
  @override
  Future<void> onClose() async => super.onClose();

  @override
  final scriptOrderList = <String>[].obs;
  @override
  final scriptModelMap = <String, ScriptModel>{}.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Updates extends GetxService implements AppUpdateService {
  int checks = 0;

  @override
  final isCheckingForUpdates = false.obs;

  @override
  Future<void> checkForUpdates() async {
    checks++;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Storage implements HomeDashboardStorage {
  @override
  dynamic read(String key) => null;

  @override
  void write(String key, dynamic value) {}
}

void main() {
  testWidgets('Only a manual check requests a frontend release', (
    tester,
  ) async {
    Get.testMode = true;
    addTearDown(Get.reset);
    final updates = _Updates();
    Get.put<AppUpdateService>(updates);
    Get.put<ScriptService>(_Scripts());
    // Keep the backend check in progress so this test stays offline.
    Get.put(HomeDashboardController(storage: _Storage()))
      ..isStartupChecking.value = true
      ..startupLoadingMessage.value = 'Loading';

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HomeView(standalone: false))),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(updates.checks, 0);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CheckUpdateButton())),
    );
    expect(updates.checks, 0);
    await tester.tap(find.byType(ElevatedButton));
    await tester.pump();
    expect(updates.checks, 1);
  });
}
