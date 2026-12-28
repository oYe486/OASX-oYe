import 'package:oasx/service/theme_service.dart';
import 'package:oasx/modules/settings/appearance_dialog.dart';
import 'package:oasx/config/theme.dart';
import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_nb_net/flutter_net.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_storage/get_storage.dart';
import 'package:get/get.dart';
import 'package:oasx/translation/i18n_content.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/modules/args/index.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/home/models/taskitem_model.dart';
import 'package:oasx/modules/home/widgets/config_workbench.dart';
import 'package:oasx/modules/home/widgets/glass.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';
import 'package:oasx/modules/home/widgets/task_status_panel.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/service/websocket_service.dart';

class _ManualAdapter implements HttpClientAdapter {
  dynamic payload;
  final responses = <String, dynamic>{};
  final requests = <RequestOptions>[];
  bool offline = false;
  RequestOptions? lastRequest;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    lastRequest = options;
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    return ResponseBody.fromString(
      jsonEncode(responses[options.path] ?? payload),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _OfflineScripts extends ScriptService {
  @override
  // The real service would open a network session.
  // ignore: must_call_super
  Future<void> onInit() async {}
  @override
  Future<void> onClose() async {}
}

class _Settings extends SettingsController {
  // Skip platform initialization in the offline harness.
  @override
  // ignore: must_call_super
  void onInit() {}
}

Future<void> snapshot(WidgetTester tester, String name) async {
  if (!Platform.environment.containsKey('OASX_SCREENSHOT_TEST')) return;
  await tester.pump();
  final repaint = tester.renderObject<RenderRepaintBoundary>(
    find.byKey(ValueKey(name == 'appearance' ? 'overlay' : 'snapshot')),
  );
  await tester.runAsync(() async {
    final image = await repaint.toImage();
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File(
      '${Directory.systemTemp.path}/v32-$name.png',
    ).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late ApiClient api;
  late _ManualAdapter adapter;

  setUpAll(() async {
    final directory = Directory.systemTemp.createTempSync('oasx-manual-api-');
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
    if (Platform.environment.containsKey('OASX_SCREENSHOT_TEST')) {
      for (final (family, file) in [
        ('Microsoft YaHei', 'msyh.ttc'),
        ('Roboto', 'msyh.ttc'),
        ('SimSun', 'simsun.ttc'),
        if (File('C:/Windows/Fonts/NotoSansSC-VF.ttf').existsSync())
          ('Noto Sans SC', 'NotoSansSC-VF.ttf'),
        if (File('C:/Windows/Fonts/NotoSerifSC-VF.ttf').existsSync())
          ('Noto Serif SC', 'NotoSerifSC-VF.ttf'),
        ('Segoe UI', 'segoeui.ttf'),
        ('MaterialIcons', ''),
      ]) {
        final path = file.isEmpty ? null : 'C:/Windows/Fonts/$file';
        await (FontLoader(family)..addFont(
              path == null
                  ? rootBundle.load('fonts/MaterialIcons-Regular.otf')
                  : File(
                      path,
                    ).readAsBytes().then((b) => ByteData.sublistView(b)),
            ))
            .load();
      }
    }
    api = ApiClient();
    api.setAddress('http://manual.invalid');
  });

  setUp(() {
    adapter = _ManualAdapter();
    NetOptions.instance.dio.httpClientAdapter = adapter;
  });

  testWidgets(
    'Desktop workspace and diagnostic report use the existing backend',
    (tester) async {
      Get.testMode = true;
      addTearDown(Get.reset);
      Get.put(ThemeService());
      Get.put<SettingsController>(_Settings());
      var dragCalls = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('window_manager'), (
            call,
          ) async {
            if (call.method == 'startDragging') dragCalls++;
            return false;
          });
      await tester.binding.setSurfaceSize(const Size(1160, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      Get.put(WebSocketService());
      final service = Get.put<ScriptService>(_OfflineScripts());
      final model = ScriptModel('demo');
      model.state.value = ScriptState.inactive;
      model.manualTaskList.add({'name': 'Orochi', 'status': '待执行'});
      service.addScriptModel(model);
      Get.put(ArgsController());
      final home = HomeDashboardController();
      home.activeScriptName.value = 'demo';
      home.activeWorkbenchTab.value = HomeWorkbenchTab.tasks;
      final item = {
        'id': 'demo_1730000000000',
        'script_name': 'demo',
        'time': '2026-12-22T09:15:00',
        'diagnosis': {
          'task': 'Orochi',
          'type': 'Timeout',
          'status': '待处理',
          'message': 'offline',
        },
      };
      adapter.responses.addAll({
        '/script_menu': {
          'Daily': ['Orochi', 'Pets'],
          'Config': ['Script', 'Restart', 'GlobalGame'],
        },
        '/logs/errors': {
          'items': [item],
        },
        '/logs/errors/demo_1730000000000': {
          ...item,
          'log': {'content': 'sample'},
          'images': [],
        },
        '/logs/diagnostics/settings/demo': {
          'save_error': true,
          'smart_cache': true,
          'screenshot_length': 10,
          'action_frames': 3,
          'page_frames': 3,
          'dedup_frames': true,
          'record_actions': true,
          'history_seconds': 60,
          'retention_days': 14,
          'mask_export': true,
        },
      });
      Future<void> waitFor(Finder target) async {
        for (int i = 0; i < 120 && target.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 15)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(target, findsWidgets);
        await tester.pump();
      }

      await tester.pumpWidget(
        GetMaterialApp(
          builder: (_, child) => RepaintBoundary(
            key: const ValueKey("overlay"),
            child: AppearanceHost(child: child!),
          ),
          theme: lightTheme,
          darkTheme: darkTheme,
          home: Scaffold(
            body: RepaintBoundary(
              key: const ValueKey('snapshot'),
              child: ConfigWorkbench(
                controller: home,
                scriptService: service,
                loadingAddScript: false,
                refreshingScripts: false,
                onAddScriptTap: () {},
                onRefreshScriptsTap: () {},
              ),
            ),
          ),
        ),
      );
      await waitFor(find.text('任务管理'));
      final themeButton = tester.getCenter(find.byIcon(Icons.contrast_rounded));
      await tester.dragFrom(
        themeButton + const Offset(60, 0),
        const Offset(40, 0),
      );
      await tester.pump();
      expect(dragCalls, 1);
      await tester.dragFrom(themeButton, const Offset(40, 0));
      await tester.pump();
      expect(dragCalls, 1);
      await waitFor(find.text('Orochi'));
      expect(find.byType(DeskSplit), findsWidgets);
      expect(find.text('Orochi'), findsWidgets);
      expect(find.text('Pets'), findsOneWidget);
      adapter.responses['/demo/Pets/args'] = {
        'pets_config': [
          {
            'name': 'pets_courtyard_affairs',
            'description': '执行前检查庭院状态',
            'type': 'boolean',
            'value': true,
          },
        ],
      };
      await snapshot(tester, 'catalog');
      await tester.tap(find.byTooltip('切换或管理配置'));
      await tester.pumpAndSettle();
      expect(find.text('管理配置与排序'), findsOneWidget);
      await tester.tapAt(const Offset(4, 4));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pets'));
      await waitFor(find.byTooltip('搜索参数'));
      await waitFor(find.text('pets_config'));
      await tester.pumpAndSettle();
      await snapshot(tester, 'editor');
      await tester.tap(find.byTooltip('搜索参数'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '庭院状态');
      await tester.pumpAndSettle();
      expect(find.text('pets_courtyard_affairs'), findsOneWidget);
      await tester.tap(find.byTooltip('外观主题'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('青竹'));
      await tester.pumpAndSettle();
      await snapshot(tester, 'appearance');
      await tester.tap(find.widgetWithText(ChoiceChip, '深色'));
      await tester.pumpAndSettle();
      final dialog = tester.element(find.byType(AppearanceDialog));
      expect(Appearance.of(dialog).id, 'jade');
      expect(Theme.of(dialog).brightness, Brightness.dark);
      await tester.tap(find.byTooltip('关闭').last);
      await tester.pumpAndSettle();
      expect(find.text('庭院状态'), findsOneWidget);
      expect(find.text('pets_courtyard_affairs'), findsOneWidget);
      await snapshot(tester, 'editor-jade');
      await tester.tap(find.byTooltip('外观主题'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('恢复默认'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('关闭').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'does_not_exist');
      await tester.pumpAndSettle();
      expect(find.text('没有匹配的参数'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.arrow_back_rounded).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('诊断').first);
      await waitFor(find.text('错误详情'));
      await tester.tap(find.text('打包错误日志'));
      await waitFor(find.text('log.txt'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('保存设置 · demo'));
      await waitFor(find.text('智能缓存'));
      await tester.pumpAndSettle();
      expect(find.text('3 张'), findsNWidgets(3));
      await tester.tap(find.text('取消').last);
      await tester.pumpAndSettle();
      await tester.binding.setSurfaceSize(const Size(620, 650));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.binding.setSurfaceSize(const Size(1080, 690));
      await tester.pump();
      await tester.tap(find.text('总览').first);
      await tester.pump();
      await waitFor(find.text('任务队列'));
      expect(find.text('实时日志'), findsOneWidget);
      expect(find.text('脚本点击范围'), findsOneWidget);
      expect(find.text('实际点击位置'), findsOneWidget);
      expect(find.text('空闲时关闭模拟器'), findsOneWidget);
      expect(find.byTooltip(I18n.homeQuickRun.tr), findsOneWidget);
      expect(find.byTooltip(I18n.homeQuickWait.tr), findsOneWidget);
      model.state.value = ScriptState.running;
      model.actualRunningTaskName.value = '八岐大蛇';
      model.runningTask.value = TaskItemModel('demo', '八岐大蛇', '');
      model.waitingTaskList.addAll([
        for (final task in ['悬赏封印', '地域鬼王', '小猫咪', '式神委派', '逢魔之时'])
          TaskItemModel('demo', task, '2026-10-20 08:30:00'),
      ]);
      model.suspendedTaskList.add({'name': '寮突破', 'status': '待恢复', 'count': 2});
      model.idleTaskList.add({
        'name': '百鬼棋局',
        'status': '待执行',
        'goal': '10 次',
        'seconds': 125,
        'count': 3,
      });
      await tester.pumpAndSettle();
      expect(find.text('执行中'), findsWidgets);
      expect(find.text('队列与待恢复'), findsOneWidget);
      expect(find.text('闲时任务'), findsOneWidget);
      await snapshot(tester, 'overview');
      final handle = find.byKey(const ValueKey('v32.layout.list0'));
      final width = tester.getSize(find.byType(TaskStatusPanel)).width;
      await tester.drag(handle, const Offset(92, 0));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(TaskStatusPanel)).width,
        greaterThan(width),
      );
      await tester.tap(find.byTooltip('重置布局'));
      await tester.pumpAndSettle();
      expect(
        tester.getSize(find.byType(TaskStatusPanel)).width,
        closeTo(width, 1),
      );
      await tester.tap(find.textContaining('并排').first);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('v32.layout.side')), findsOneWidget);
      await snapshot(tester, 'side');
      await tester.tap(find.byTooltip('放大画面'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('返回总览'), findsOneWidget);
      await tester.tap(find.byTooltip('返回总览'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('打开日志中心'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.text('总览').first);
      await tester.pumpAndSettle();
      for (final size in const [
        Size(260, 420),
        Size(320, 834),
        Size(736, 695),
        Size(760, 510),
        Size(1024, 780),
        Size(1440, 900),
      ]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpAndSettle();
        if (size.width == 320) await snapshot(tester, "narrow");
        expect(tester.takeException(), isNull, reason: size.toString());
      }
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets(
    'appearance restores legacy darkness and saved palette, tracks system',
    (tester) async {
      addTearDown(Get.reset);
      final storage = GetStorage();
      storage.remove(ThemeService.preferenceKey);
      storage.write(StorageKey.dark.name, true);
      final first = Get.put(ThemeService());
      expect(first.isDarkMode, isTrue);
      expect(first.palette, Appearance.classic);
      first.choose(appearance: Appearance.options.last, mode: ThemeMode.system);
      await Get.delete<ThemeService>(force: true);
      final restored = Get.put(ThemeService());
      expect(restored.palette.id, 'slate');
      expect(restored.themeMode, ThemeMode.system);
      final dispatcher = tester.platformDispatcher;
      addTearDown(dispatcher.clearPlatformBrightnessTestValue);
      dispatcher.platformBrightnessTestValue = Brightness.dark;
      expect(restored.isDarkMode, isTrue);
      dispatcher.platformBrightnessTestValue = Brightness.light;
      expect(restored.isDarkMode, isFalse);
      restored.switchTheme();
      expect(restored.themeMode, ThemeMode.dark);
      await tester.binding.setSurfaceSize(const Size(260, 420));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        GetMaterialApp(
          builder: (_, child) => AppearanceHost(child: child!),
          home: const Scaffold(body: AppearanceDialog()),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      for (final palette in Appearance.options) {
        restored.choose(appearance: palette);
        await tester.pumpAndSettle();
        expect(
          Appearance.of(tester.element(find.byType(AppearanceDialog))),
          palette,
        );
      }
      await tester.pumpWidget(const SizedBox());
      storage.remove(ThemeService.preferenceKey);
      storage.remove(StorageKey.dark.name);
      await tester.pumpAndSettle();
    },
  );
}
