import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/config/theme.dart';
import 'package:oasx/modules/common/models/storage_key.dart';
import 'package:oasx/service/system_tray_service.dart';

class ThemeService extends GetxService with WidgetsBindingObserver {
  ThemeService({GetStorage? storage}) : _storage = storage ?? GetStorage();
  final GetStorage _storage;
  static const preferenceKey = 'v32.appearance';
  final _mode = ThemeMode.light.obs;
  final _palette = Appearance.classic.obs;
  final _systemDark = false.obs;
  ThemeMode get themeMode => _mode.value;
  Appearance get palette => _palette.value;
  bool get isDarkMode => themeMode == ThemeMode.system
      ? _systemDark.value
      : themeMode == ThemeMode.dark;

  @override
  void onInit() {
    super.onInit();
    final value = _storage.read(preferenceKey);
    final saved = value is Map ? value : const {};
    _mode.value = ThemeMode.values.firstWhere(
      (m) => m.name == saved['mode'],
      orElse: () => _storage.read(StorageKey.dark.name) == true
          ? ThemeMode.dark
          : ThemeMode.light,
    );
    _palette.value = Appearance.options.firstWhere(
      (p) => p.id == saved['palette'],
      orElse: () => Appearance.classic,
    );
    WidgetsBinding.instance.addObserver(this);
    didChangePlatformBrightness();
    _syncTray();
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void didChangePlatformBrightness() {
    _systemDark.value =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
        Brightness.dark;
    if (themeMode == ThemeMode.system) _syncTray();
  }

  void _syncTray() {
    if (Get.isRegistered<SystemTrayService>()) {
      Get.find<SystemTrayService>().syncTrayTheme(isDarkMode);
    }
  }

  void switchTheme([bool? dark]) =>
      choose(mode: (dark ?? !isDarkMode) ? ThemeMode.dark : ThemeMode.light);

  Future<void> choose({Appearance? appearance, ThemeMode? mode}) {
    if (appearance != null) _palette.value = appearance;
    if (mode != null) _mode.value = mode;
    _syncTray();
    return _storage.write(preferenceKey, {
      'mode': themeMode.name,
      'palette': palette.id,
    });
  }
}

/// Keep the navigator and all open routes alive while changing appearance.
class AppearanceHost extends StatelessWidget {
  const AppearanceHost({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final service = Get.find<ThemeService>();
    return Obx(
      () => AnimatedTheme(
        data: desktopTheme(
          service.isDarkMode ? Brightness.dark : Brightness.light,
          service.palette,
        ),
        duration: const Duration(milliseconds: 180),
        child: child,
      ),
    );
  }
}
