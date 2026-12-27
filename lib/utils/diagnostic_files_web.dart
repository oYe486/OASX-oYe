import 'dart:typed_data';
import 'browser_download_web.dart';

Future<String> storeBundle(Uint8List bytes, String name) async {
  await downloadBytesToBrowser(bytes, name, mimeType: 'application/zip');
  return name;
}

Future<bool> deliverBundle(String path, bool copy) async => false;
