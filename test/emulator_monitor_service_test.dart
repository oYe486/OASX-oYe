import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_nb_net/flutter_net.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/service/emulator_monitor_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  final backendRoot = Platform.environment['OASX_TEST_BACKEND_ROOT'];
  test('video service starts with venv and leaves other APIs untouched', () async {
    final folder = Directory.systemTemp.createTempSync('oasx-monitor-test-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => folder.path,
        );
    GetStorage('GetStorage', folder.path);
    await GetStorage.init();
    await GetStorage().write(StorageKey.rootPathServer.name, backendRoot);
    final service = EmulatorMonitorService.instance;
    final client = HttpClient();
    try {
      final video = RequestOptions(
        baseUrl: 'http://127.0.0.1:22288',
        path: '/monitor/stream',
      );
      await service.rewrite(video);
      expect(video.baseUrl, isNot('http://127.0.0.1:22288'));
      final request = await client.getUrl(Uri.parse('${video.baseUrl}/health'));
      final response = await request.close();
      expect(response.statusCode, 200);
      final health = jsonDecode(await utf8.decoder.bind(response).join()) as Map;
      expect(health['ready'], true);
      for (final path in ['/stats/probe', '/logs/probe', '/config/export']) {
        final options = RequestOptions(baseUrl: 'http://127.0.0.1:22288', path: path);
        await service.rewrite(options);
        expect(options.baseUrl, 'http://127.0.0.1:22288');
      }
      final remote = RequestOptions(baseUrl: 'http://192.0.2.1:22288', path: '/monitor/stream');
      await expectLater(service.rewrite(remote), throwsStateError);
      Process.killPid(health['pid'] as int);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      final next = RequestOptions(baseUrl: 'http://127.0.0.1:22288', path: '/monitor/stream');
      await service.rewrite(next);
      expect(next.baseUrl, isNot(video.baseUrl));
      await GetStorage().write(StorageKey.rootPathServer.name, folder.path);
      await expectLater(service.rewrite(next), throwsStateError);
    } finally {
      service.dispose();
      client.close(force: true);
      await GetStorage().erase();
    }
  }, skip: backendRoot == null);
}
