part of 'script_service.dart';

extension ScriptServiceWsX on ScriptService {
  Future<void> connectScript(String name) async {
    if (!scriptModelMap.containsKey(name)) {
      addScriptModel(name);
    }
    wsService.removeAllListeners(name);
    final client = await wsService.connect(
      name: name,
      listener: (mg) => wsListener(mg, name),
    );
    client.status.listen(
      (wsStatus) => scriptModelMap[name]?.update(state: wsStatus.scriptState),
    );
  }

  Future<void> startScript(String name) async {
    if (!scriptModelMap.containsKey(name)) return;
    if (isRunning(name)) return;
    final trace = ScheduleActionTrace.begin(
      action: 'start',
      source: 'configuration',
      script: name,
    );
    try {
      await connectScript(name);
      await wsService.send(name, 'start');
      trace.record('sent');
    } catch (_) {
      trace.record('failed', success: false);
      rethrow;
    }
  }

  void wsListener(dynamic message, String name) {
    if (message is! String) {
      printError(info: 'Websocket push data is not of type string and map');
      return;
    }
    if (!message.startsWith('{') || !message.endsWith('}')) {
      return;
    }
    final data = jsonDecode(message) as Map<String, dynamic>;
    if (data.containsKey('state')) {
      scriptModelMap[name]!.update(state: ScriptState.getState(data['state']));
      if (data['state'] != 1) scriptModelMap[name]!.suspendedTaskList.clear();
      final error = data['error']?.toString().trim() ?? '';
      if (error.isNotEmpty) {
        printError(info: '[$name] $error');
        if (Get.overlayContext != null) {
          Get.snackbar(I18n.error.tr, '$name · $error');
        }
      }
      return;
    }
    if (!data.containsKey('schedule')) {
      return;
    }

    final run = data['schedule']['running'] as Map;
    final pending = data['schedule']['pending'] as List<dynamic>;
    final waiting = data['schedule']['waiting'] as List<dynamic>;
    scriptModelMap[name]!.actualRunningTaskName.value =
        data['schedule'].containsKey('active_task')
        ? data['schedule']['active_task']?.toString() ?? ''
        : null;
    scriptModelMap[name]!.suspendedTaskList.value =
        ((data['schedule']['suspended'] ?? const []) as List)
            .map((entry) => Map<String, dynamic>.from(entry as Map))
            .toList();
    scriptModelMap[name]!.immediateTaskList.value =
        ((data['schedule']['immediate'] ?? const []) as List)
            .map((entry) => Map<String, dynamic>.from(entry as Map))
            .toList();
    scriptModelMap[name]!.manualTaskList.value =
        ((data['schedule']['manual'] ?? const []) as List)
            .map((entry) => Map<String, dynamic>.from(entry as Map))
            .toList();
    scriptModelMap[name]!.idleTaskList.value =
        ((data['schedule']['idle'] ?? const []) as List)
            .map((entry) => Map<String, dynamic>.from(entry as Map))
            .toList();
    final runningTask = run.isNotEmpty
        ? TaskItemModel(name, run['name'], run['next_run'])
        : TaskItemModel.empty();
    final pendingList = pending
        .map((e) => TaskItemModel(name, e['name'], e['next_run']))
        .toList();
    final waitingList = waiting
        .map((e) => TaskItemModel(name, e['name'], e['next_run']))
        .toList();
    scriptModelMap[name]!.update(
      runningTask: runningTask,
      pendingTaskList: pendingList,
      waitingTaskList: waitingList,
    );
  }

  Future<void> stopScript(String name) async {
    if (!scriptModelMap.containsKey(name)) return;
    await wsService.send(name, 'stop');
  }
}
