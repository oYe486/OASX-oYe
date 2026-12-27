import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_nb_net/flutter_net.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/modules/server/models/deploy_python_config.dart';

/// Owns only the local emulator video service, independent of backend APIs.
class EmulatorMonitorService {
  static final instance = EmulatorMonitorService();
  static const assetNames = [
    'monitor_bridge.py',
    'live_input.py',
    'monitor_config.py',
    'emulator_monitor.py',
    'scrcpy-server-v3.3.4',
    'SCRCPY_LICENSE',
    'av-16.1.0-cp310-cp310-win_amd64.whl',
  ];
  Process? _process;
  Future<Directory>? _assets;
  Future<void>? _initializing;
  String _identity = '';
  String? _url;
  int _generation = 0;

  void dispose() {
    _generation++;
    _process?.kill();
    _process = null;
    _url = null;
    _identity = '';
  }

  Future<Directory> _extractAssets() async {
    final directory = await Directory.systemTemp.createTemp('oasx-monitor-');
    for (final name in assetNames) {
      final bytes = await rootBundle.load('assets/monitor/$name');
      await File('${directory.path}/$name').writeAsBytes(
        bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
        flush: true,
      );
    }
    return directory;
  }

  Future<void> rewrite(RequestOptions options) async {
    if (options.path != '/monitor/stream') return;
    final backend = Uri.tryParse(options.baseUrl);
    if (backend == null ||
        backend.scheme != 'http' ||
        !['127.0.0.1', 'localhost', '::1'].contains(backend.host)) {
      throw StateError('模拟器监视仅支持本机后端');
    }
    final root =
        GetStorage().read<String>(StorageKey.rootPathServer.name) ?? '';
    if (root.isEmpty || !File('$root/config/deploy.yaml').existsSync()) {
      throw StateError('请先设置有效的后端目录');
    }
    final identity = '${options.baseUrl}|${Directory(root).absolute.path}';
    while (_initializing != null) {
      await _initializing;
    }
    if (_identity != identity || _url == null) {
      final operation = _start(root, identity);
      _initializing = operation;
      try {
        await operation;
      } finally {
        if (identical(_initializing, operation)) _initializing = null;
      }
    }
    if (_identity != identity || _url == null) {
      throw StateError('模拟器视频服务尚未就绪');
    }
    options.baseUrl = _url!;
  }

  Future<void> _start(String root, String identity) async {
    dispose();
    final generation = _generation;
    final assets = await (_assets ??= _extractAssets());
    if (generation != _generation) return;
    final process = await Process.start(
      DeployPythonConfig.read(root).getPythonPath(root),
      ['-B', '-u', '${assets.path}/monitor_bridge.py'],
      workingDirectory: root,
      environment: {
        'OASX_BACKEND_ROOT': Directory(root).absolute.path,
        'OASX_FRONTEND_PID': pid.toString(),
        'PYTHONIOENCODING': 'utf-8',
      },
    );
    if (generation != _generation) {
      process.kill();
      return;
    }
    _process = process;
    final ready = Completer<String>();
    var errorOutput = '';
    process.stderr.transform(utf8.decoder).listen((text) {
      errorOutput = '$errorOutput$text';
      if (errorOutput.length > 2000) {
        errorOutput = errorOutput.substring(errorOutput.length - 2000);
      }
    });
    process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          if (line.startsWith('OASX_MONITOR_URL=') && !ready.isCompleted) {
            ready.complete(line.substring('OASX_MONITOR_URL='.length));
          }
        });
    process.exitCode.then((code) {
      if (identical(_process, process)) {
        _process = null;
        _url = null;
      }
      if (!ready.isCompleted) {
        ready.completeError(StateError('视频服务启动失败 ($code): $errorOutput'));
      }
    });
    try {
      final url = await ready.future.timeout(const Duration(seconds: 10));
      if (generation == _generation && identical(_process, process)) {
        _identity = identity;
        _url = url;
      }
    } catch (_) {
      if (generation == _generation) dispose();
      rethrow;
    }
  }
}
