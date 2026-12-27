import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/modules/common/models/storage_key.dart';

/// Restrict reports to the configured local installation. No network fallback.
/// Exception messages may contain field values, so store types and code frames only.
void installFrontendReports() {
  if (!Platform.isWindows) return;
  final original = FlutterError.onError;
  final asyncHandler = PlatformDispatcher.instance.onError;
  final storage = GetStorage();
  final timer = Stopwatch()..start();
  int last = -60000;
  void capture(Object error, StackTrace? stack) {
    if (timer.elapsedMilliseconds - last < 60000 ||
        storage.read('desk.reportFrontend') == false) {
      return;
    }
    final root = storage.read<String>(StorageKey.rootPathServer.name);
    if (root == null || !RegExp(r'^[a-zA-Z]:[\\/]').hasMatch(root)) return;
    last = timer.elapsedMilliseconds;
    unawaited(writeFrontendReport(root, error, stack));
  }

  FlutterError.onError = (details) {
    try {
      capture(details.exception, details.stack);
    } finally {
      original?.call(details);
    }
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    capture(error, stack);
    return asyncHandler?.call(error, stack) ?? false;
  };
}

Future<void> writeFrontendReport(
  String root,
  Object error,
  StackTrace? stack,
) async {
  try {
    if (!await File('$root/server.py').exists() ||
        !await Directory('$root/module/server').exists()) {
      return;
    }
    final type = error.runtimeType.toString();
    final lines = (stack ?? StackTrace.current)
        .toString()
        .split('\n')
        .where((line) => RegExp(r'package:(?:oasx|flutter)/').hasMatch(line))
        .take(50)
        .map((s) => s.trim())
        .toList();
    final frames = lines.join('\n');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final folder = Directory('$root/log/error/OASX_$stamp');
    if (await folder.exists()) return;
    await folder.create(recursive: true);
    await File(
      '$root/log/error/OASX_$stamp/log.txt',
    ).writeAsString('$type\n$frames');
    await File('$root/log/error/OASX_$stamp/diagnosis.json').writeAsString(
      jsonEncode({
        'source': 'frontend',
        'task': '前端界面',
        'type': type,
        'stack': frames,
        'location': lines.isEmpty ? '' : lines.first,
        'environment': {'系统': Platform.operatingSystem, '来源': 'OASX'},
      }),
    );
  } catch (_) {
    // Reporting is best effort, including while Flutter is already handling a failure.
  }
}
