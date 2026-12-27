import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_nb_net/flutter_net.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/modules/common/models/storage_key.dart';

class _UpdateAdapter implements HttpClientAdapter {
  dynamic payload;
  bool offline = false;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    lastRequest = options;
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    return ResponseBody.fromString(
      jsonEncode(payload),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ApiClient api;
  late _UpdateAdapter adapter;

  setUpAll(() async {
    final directory = Directory.systemTemp.createTempSync('oasx-updater-api-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => directory.path,
        );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/connectivity'),
          (_) async => 'wifi',
        );
    GetStorage('GetStorage', directory.path);
    await GetStorage.init();
    await GetStorage().write(
      StorageKey.temporaryDirectory.name,
      directory.path,
    );
    api = ApiClient();
    api.setAddress('http://updater.invalid');
  });

  setUp(() {
    adapter = _UpdateAdapter();
    NetOptions.instance.dio.httpClientAdapter = adapter;
  });

  test(
    'check unwraps transport envelope and keeps domain error and reason',
    () async {
      adapter.payload = {
        'state': 'checked',
        'error': '',
        'is_update': false,
        'update_available': true,
        'dirty': true,
        'reason': '存在本地修改',
        'current_commit': ['abc', 'a', 't', 's'],
      };
      final result = await api.getUpdateInfo();
      expect(result.statusText, '存在本地修改');
      expect(result.currentCommit.first, 'abc');
      expect(result.hasError, isFalse);
      adapter.payload = {'state': 'error', 'error': 'fetch failed'};
      expect((await api.getUpdateInfo()).statusText, 'fetch failed');
    },
  );

  test('execute posts and returns structured applied result', () async {
    adapter.payload = {
      'success': true,
      'updated': true,
      'restart_required': true,
      'state': 'updated',
      'error': '',
    };
    final result = await api.getExecuteUpdate();
    expect(adapter.lastRequest!.method, 'POST');
    expect(adapter.lastRequest!.path, '/home/execute_update');
    expect(result.updated, isTrue);
    expect(result.restartRequired, isTrue);
    expect(result.hasError, isFalse);
  });

  test(
    'status is read without fetch and offline is an explicit error',
    () async {
      adapter.payload = {'state': 'idle', 'restart_required': false};
      expect((await api.getUpdateStatus()).hasError, isFalse);
      expect(adapter.lastRequest!.path, '/home/update_status');
      adapter.offline = true;
      expect((await api.getUpdateInfo()).hasError, isTrue);
    },
  );
}
