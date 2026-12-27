import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oasx/modules/server/controllers/server_controller.dart';

class FailingInstallerController extends ServerController {
  final commands = <String>[];

  @override
  Future<bool> runShell(
    String command, {
    bool allowFailure = false,
    bool ignorePythonwNotRunning = false,
  }) async {
    commands.add(command);
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final storage = Directory.systemTemp.createTempSync('oas deploy storage ');
  setUpAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => storage.path,
        );
  });
  // GetStorage keeps a file lock until the test isolate exits.
  Future<FailingInstallerController> controllerFor(int port) async {
    final root = Directory.systemTemp.createTempSync('oas frontend deploy ');
    addTearDown(() => root.deleteSync(recursive: true));
    final config = File('${root.path}/config/deploy.yaml');
    config.parent.createSync(recursive: true);
    config.writeAsStringSync('Deploy:\n  Webui:\n    WebuiPort: $port\n');
    return FailingInstallerController()..rootPathServer.value = root.path;
  }

  test(
    'failed installer never starts backend and releases loading state',
    () async {
      final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = socket.port;
      await socket.close();
      final controller = await controllerFor(port);
      await controller.run();
      expect(controller.commands, hasLength(1));
      expect(controller.commands.single, contains('deploy.installer'));
      expect(controller.isDeployLoading.value, isFalse);
    },
  );

  test('occupied port blocks dependency changes and server startup', () async {
    final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    socket.listen((client) => client.destroy());
    addTearDown(socket.close);
    final controller = await controllerFor(socket.port);
    await controller.run();
    expect(controller.commands, isEmpty);
    expect(controller.isDeployLoading.value, isFalse);
  });
}
