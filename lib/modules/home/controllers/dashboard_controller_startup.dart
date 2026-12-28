part of 'dashboard_controller.dart';

extension HomeDashboardStartupX on HomeDashboardController {
  Future<void> checkStartupConnection() async {
    if (HomeDashboardController._hasCheckedStartupConnection) {
      return;
    }
    HomeDashboardController._hasCheckedStartupConnection = true;
    await _runStartupConnectionCheck(
      enableAutoDeploy: true,
      showFailureSnack: true,
      triggerAutoRun: true,
    );
  }

  Future<void> refreshAfterSettingsChanged() async {
    await _scriptService.resetDashboardState();
    await _runStartupConnectionCheck(
      enableAutoDeploy: true,
      showFailureSnack: true,
      triggerAutoRun: true,
    );
  }

  Future<void> retryStartupConnection() async {
    await _runStartupConnectionCheck(
      enableAutoDeploy: false,
      showFailureSnack: false,
      triggerAutoRun: false,
    );
  }

  Future<void> refreshAfterExternalConnected() async {
    if (isStartupChecking.value) {
      return;
    }
    isStartupChecking.value = true;
    try {
      await _refreshScriptsAfterConnected(triggerAutoRun: true);
    } finally {
      isStartupChecking.value = false;
      startupLoadingMessage.value = '';
    }
  }

  void markConnectionFailedFromKillServer() {
    isStartupChecking.value = false;
    isStartupAutoDeploying.value = false;
    startupLoadingMessage.value = '';
    isStartupConnectionFailed.value = true;
  }

  Future<void> _runStartupConnectionCheck({
    required bool enableAutoDeploy,
    required bool showFailureSnack,
    required bool triggerAutoRun,
  }) async {
    if (isStartupChecking.value) {
      return;
    }
    isStartupChecking.value = true;
    isStartupConnectionFailed.value = false;
    try {
      if (PlatformUtils.isWeb && !ApiClient().hasConfiguredBackendAddress) {
        isStartupConnectionFailed.value = true;
        return;
      }
      startupLoadingMessage.value = I18n.homeLoadingAutoLogin;
      var connected = await _probeAddress();
      // A stopped local server is expected before automatic deployment.
      if (!connected &&
          enableAutoDeploy &&
          PlatformUtils.isDesktop &&
          Get.isRegistered<SettingsController>() &&
          Get.find<SettingsController>().autoDeploy.value) {
        connected = await _deployAndReconnect();
      }
      if (!connected) {
        isStartupConnectionFailed.value = true;
        if (showFailureSnack) {
          Get.snackbar(I18n.loginError.tr, I18n.loginErrorMsg.tr);
        }
        return;
      }
      await _refreshScriptsAfterConnected(triggerAutoRun: triggerAutoRun);
      await _refreshTranslationsAfterLogin();
    } finally {
      isStartupChecking.value = false;
      startupLoadingMessage.value = '';
    }
  }

  Future<bool> _deployAndReconnect() async {
    final serverController = Get.isRegistered<ServerController>()
        ? Get.find<ServerController>()
        : Get.put<ServerController>(ServerController(), permanent: true);
    startupLoadingMessage.value = I18n.homeLoadingAutoDeploying;
    isStartupAutoDeploying.value = true;
    try {
      await serverController.run();
      await _waitUntilDeployFinished(serverController);
    } finally {
      isStartupAutoDeploying.value = false;
    }

    startupLoadingMessage.value = I18n.homeLoadingAutoLogin;
    return _waitForAddressConnected();
  }

  Future<void> _refreshScriptsAfterConnected({
    required bool triggerAutoRun,
  }) async {
    isStartupConnectionFailed.value = false;
    startupLoadingMessage.value = I18n.homeLoadingConfigDetail;
    await _scriptService.reloadFromServer();

    if (!triggerAutoRun) {
      return;
    }
    unawaited(_scriptService.autoRunScript());
  }

  Future<void> _refreshTranslationsAfterLogin() async {
    if (!Get.isRegistered<LocaleService>()) {
      return;
    }
    try {
      await Get.find<LocaleService>().refreshTransFromRemote();
    } catch (_) {
      // Keep login flow working even if translation refresh fails.
    }
  }

  Future<bool> _waitForAddressConnected({
    int retries = 10,
    Duration delay = const Duration(milliseconds: 500),
  }) async {
    for (var i = 0; i < retries; i++) {
      final connected = await _probeAddress();
      if (connected) {
        return true;
      }
      if (i < retries - 1) {
        await Future.delayed(delay);
      }
    }
    return false;
  }

  Future<void> _waitUntilDeployFinished(ServerController controller) async {
    var retries = 0;
    while (controller.isDeployLoading.value && retries < 20) {
      retries += 1;
      await Future.delayed(const Duration(milliseconds: 250));
    }
  }
}
