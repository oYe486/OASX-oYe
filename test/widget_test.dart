import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/index.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/server/index.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';
import 'package:oasx/modules/settings/system_card.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/service/app_update_service.dart';
import 'package:oasx/service/script_service.dart';

class _Scripts extends GetxService implements ScriptService {
  @override
  Future<void> onInit() async => super.onInit();
  @override
  Future<void> onClose() async => super.onClose();

  @override
  final autoScriptList = <String>[].obs;
  int reloads = 0;
  @override
  Future<void> resetDashboardState() async {}
  @override
  Future<void> reloadFromServer() async {
    reloads++;
  }

  @override
  final scriptOrderList = <String>[].obs;
  @override
  final scriptModelMap = <String, ScriptModel>{}.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Settings extends GetxController implements SettingsController {
  @override
  final autoDeploy = true.obs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Server extends GetxController implements ServerController {
  final deployed = Completer<void>();
  @override
  final isDeployLoading = false.obs;

  @override
  Future<void> run() async {
    isDeployLoading.value = true;
    await deployed.future;
    isDeployLoading.value = false;
  }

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
  for (final scenario in [
    'ready after retry',
    'deployment failed',
    'disabled',
  ]) {
    testWidgets('startup login feedback: $scenario', (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
      final scripts = _Scripts();
      Get.put<ScriptService>(scripts);
      final settings = Get.put<SettingsController>(_Settings());
      settings.autoDeploy.value = scenario != 'disabled';
      final server = _Server();
      Get.put<ServerController>(server);
      var attempts = 0;
      final dashboard = HomeDashboardController(
        storage: _Storage(),
        probeAddress: () async =>
            ++attempts >= 3 && scenario == 'ready after retry',
      );
      final startup = dashboard.refreshAfterSettingsChanged();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      if (settings.autoDeploy.value) {
        expect(dashboard.isStartupAutoDeploying.value, isTrue);
        expect(Get.isSnackbarOpen, isFalse);
        server.deployed.complete();
        await tester.pump();
        expect(Get.isSnackbarOpen, isFalse);
        for (var i = 0; i < 9 && dashboard.isStartupChecking.value; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
      } else {
        expect(server.isDeployLoading.value, isFalse);
      }
      await startup;
      await tester.pump(const Duration(milliseconds: 400));
      final failed = scenario != 'ready after retry';
      expect(dashboard.isStartupConnectionFailed.value, failed);
      expect(scripts.reloads, failed ? 0 : 1);
      expect(
        find.text(I18n.loginError.tr),
        failed ? findsOneWidget : findsNothing,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  }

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
