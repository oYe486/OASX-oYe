import 'dart:io';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

Future<String> storeBundle(Uint8List bytes, String filename) async {
  final docs = await getApplicationDocumentsDirectory();
  final folder = Directory(
    '${docs.path}${Platform.pathSeparator}OASX${Platform.pathSeparator}Diagnostics',
  );
  await folder.create(recursive: true);
  final file = File('${folder.path}${Platform.pathSeparator}$filename');
  await file.create(exclusive: true);
  try {
    await file.writeAsBytes(bytes, flush: true);
  } catch (_) {
    await file.delete();
    rethrow;
  }
  return file.path;
}

Future<bool> deliverBundle(String path, bool copy) async {
  if (!await File(path).exists()) throw const FileSystemException('文件已移动');
  if (Platform.isWindows && copy) {
    return await const MethodChannel(
          'oasx/archive',
        ).invokeMethod<bool>('copy', path) ??
        false;
  }
  if (Platform.isWindows) {
    await Process.start('explorer.exe', ['/select,', path]);
  } else if (Platform.isMacOS) {
    await Process.start('open', ['-R', path]);
  } else if (Platform.isLinux) {
    await Process.start('xdg-open', [File(path).parent.path]);
  }
  return false;
}
