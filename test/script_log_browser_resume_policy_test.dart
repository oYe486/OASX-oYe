import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/modules/log/script_log_browser_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // The API client initializes its cache when switching to the error tab.
    final dir = Directory.systemTemp.createTempSync('oas-log-tabs-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );
    GetStorage('GetStorage', dir.path);
    await GetStorage.init();
    await GetStorage().write(StorageKey.temporaryDirectory.name, dir.path);
  });

  test('log browser wraps lines by default', () {
    final controller = ScriptLogBrowserController(scriptName: 'demo');

    expect(controller.wrapLines.value, isTrue);
  });

  test('auto-scroll info view marks latest refresh on hide', () {
    final controller = ScriptLogBrowserController(scriptName: 'demo');

    controller.handleInfoViewHidden();

    expect(controller.shouldRefreshLatestOnInfoResume, isTrue);
  });

  test('manual info view keeps current restore policy on hide', () {
    final controller = ScriptLogBrowserController(scriptName: 'demo');
    controller.autoScroll.value = false;

    controller.handleInfoViewHidden();

    expect(controller.shouldRefreshLatestOnInfoResume, isFalse);
  });

  testWidgets('switching from info to error preserves latest refresh intent', (
    tester,
  ) async {
    final controller = ScriptLogBrowserController(scriptName: 'demo');
    try {
      controller.selectTab(ScriptLogBrowserTab.error);
      await tester.pump();
      expect(controller.shouldRefreshLatestOnInfoResume, isTrue);
    } finally {
      await controller.suspend();
    }
    expect(controller.errorListRefreshTimer, isNull);
  });
}
