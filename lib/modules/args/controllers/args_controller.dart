part of args;

class ArgsController extends GetxController {
  final groups = Rx<List<GroupsModel>>([]);
  final groupsName = Rx<List<String>>([]);
  final groupsData = Rx<Map<String, GroupsModel>>({});
  final dirtyFieldKeys = <String>{}.obs;
  final fieldErrors = <String, String>{}.obs;
  final isDraftMode = false.obs;
  final isSavingDraft = false.obs;
  final recalculateSchedule = false.obs;
  final scopeScriptCount = 1.obs;
  static const String schedulerGroup = 'scheduler';
  static const String nextRunArg = 'next_run';
  static const String enableArg = 'enable';
  static final RegExp _dateTimePattern = RegExp(
    r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$',
  );
  static final RegExp _timePattern = RegExp(r'^\d{2}:\d{2}:\d{2}$');
  static final RegExp _timeDeltaPattern = RegExp(r'^\d{2,} \d{2}:\d{2}:\d{2}$');

  final Map<String, dynamic> _originalValues = {};
  int _loadGeneration = 0;
  String _loadedConfig = '';
  String _loadedTask = '';
  List<String> _scopeScripts = const [];
  SaveArgumentCallback? _saveArgumentOverride;
  ScheduleTargets? _scheduleTargets;
  final Map<String, SchedulePlan> _appliedSchedules = {};

  static bool isImmediateSchedulingField(String group, String argument) {
    return group == schedulerGroup && argument == nextRunArg;
  }

  bool isArgumentVisible(String group, ArgumentModel argument) {
    if (group == schedulerGroup &&
        (argument.title == enableArg || argument.title == 'execution_mode')) {
      return true;
    }
    if (argument.executionModes.isNotEmpty &&
        !argument.executionModes.contains(executionMode)) {
      return false;
    }
    return argument.timingRules.isEmpty ||
        argument.timingRules.contains(timingRule?.value);
  }

  void loadModel(Map<String, dynamic> json) {
    groups.value = [];
    json.forEach((key, value) {
      groups.value.add(GroupsModel(groupName: key, members: value));
    });
  }

  void loadModelfromStr(String json) {
    loadModel(jsonDecode(json));
  }

  Future<void> loadGroups({
    String config = '',
    String task = '',
    bool stagingMode = false,
    List<String> scopeScripts = const [],
    SaveArgumentCallback? saveArgumentOverride,
    ScheduleTargets? scheduleTargets,
  }) async {
    final generation = ++_loadGeneration;
    _loadedConfig = config;
    _loadedTask = task;
    updateScopeScripts(scopeScripts, config: config);
    _saveArgumentOverride = saveArgumentOverride;
    _scheduleTargets = scheduleTargets;
    _appliedSchedules.clear();
    recalculateSchedule.value = false;
    isDraftMode.value = stagingMode;
    dirtyFieldKeys.clear();
    fieldErrors.clear();
    _originalValues.clear();

    final groupsMap = <String, GroupsModel>{};
    if (SettingsLayout.pages.containsKey(task)) {
      final sections = await SettingsLayout.load(config, task);
      for (final section in sections.entries) {
        groupsMap[section.key] = GroupsModel(
          groupName: section.key,
          members: [
            for (final field in section.value)
              ArgumentModel.fromJson(field.data, source: field.source),
          ],
        );
      }
    } else {
      final json = await ApiClient().getScriptTask(config, task);
      for (final entry in json.entries) {
        groupsMap[entry.key] = GroupsModel(
          groupName: entry.key,
          members: [
            for (final item in entry.value) ArgumentModel.fromJson(item),
          ],
        );
      }
    }
    // A slower settings request may finish after switching task or profile.
    if (generation != _loadGeneration) return;
    groupsData.value = groupsMap;
    groupsName.value = groupsMap.keys.toList();
    _snapshotOriginalValues();
  }

  Future<dynamic> getArgValue(
    String config,
    String task,
    String group,
    String argument,
  ) {
    if (groupsData.value.isEmpty) {
      loadGroups(config: config, task: task);
    }
    return groupsData.value[group]!.members
        .map((e) => e as ArgumentModel)
        .firstWhere((element) => element.title == argument)
        .value;
  }

  Future<bool> setArgument(
    String? config,
    String? task,
    String group,
    String argument,
    String type,
    dynamic value,
  ) async {
    if (config == null || task == null || config.isEmpty || task.isEmpty) {
      return false;
    }
    final ret = await ApiClient().putScriptArg(
      config,
      task,
      group,
      argument,
      type,
      value,
    );
    if (ret && group == schedulerGroup) {
      await Get.find<WebSocketService>().send(config, 'get_schedule');
    }
    return ret;
  }

  Future<bool> updateScriptTaskNextRun(
    String config,
    String task,
    String nextRun,
  ) async {
    return setArgument(
      config,
      task,
      schedulerGroup,
      nextRunArg,
      'next_run',
      nextRun,
    );
  }

  Future<bool> updateScriptTask(String config, String task, bool enable) async {
    return setArgument(
      config,
      task,
      schedulerGroup,
      enableArg,
      'boolean',
      enable,
    );
  }

  void stageArgumentChange(
    String group,
    String argument,
    dynamic value,
    String type,
  ) {
    final model = findArgument(group, argument);
    if (model == null) {
      return;
    }
    if (group == schedulerGroup) {
      _appliedSchedules.clear();
      if (argument == nextRunArg || argument == 'execution_mode') {
        recalculateSchedule.value = false;
      }
    }
    model.value = value;
    final key = _fieldKey(group, argument);
    if (_isEqualValue(_originalValues[key], value)) {
      dirtyFieldKeys.remove(key);
    } else {
      dirtyFieldKeys.add(key);
    }
    if (hasPendingTimingOptions) recalculateSchedule.value = false;
    final error = validateArgument(model, value);
    if (error == null || error.isEmpty) {
      fieldErrors.remove(key);
    } else {
      fieldErrors[key] = error;
    }
    if (!dirtyFieldKeys.contains(key)) {
      fieldErrors.remove(key);
    }
    fieldErrors.refresh();
    groupsData.refresh();
  }

  void discardDraftField(String group, String argument) {
    if (group == schedulerGroup) _appliedSchedules.clear();
    final key = _fieldKey(group, argument);
    final model = findArgument(group, argument);
    final hasOriginal = _originalValues.containsKey(key);
    var shouldRefreshModel = false;
    if (model != null &&
        hasOriginal &&
        !_isEqualValue(model.value, _originalValues[key])) {
      model.value = _originalValues[key];
      shouldRefreshModel = true;
    }
    final removedDirty = dirtyFieldKeys.remove(key);
    final removedError = fieldErrors.remove(key) != null;
    if (!shouldRefreshModel && !removedDirty && !removedError) {
      return;
    }
    dirtyFieldKeys.refresh();
    fieldErrors.refresh();
    if (shouldRefreshModel) {
      groups.refresh();
      groupsData.refresh();
    }
  }

  ArgumentModel? findArgument(String group, String argument) {
    final groupModel = groupsData.value[group];
    if (groupModel == null) {
      return null;
    }
    return groupModel.members.cast<ArgumentModel>().firstWhereOrNull(
      (item) => item.title == argument,
    );
  }

  bool isFieldDirty(String group, String argument) {
    return dirtyFieldKeys.contains(_fieldKey(group, argument));
  }

  String? fieldError(String group, String argument) {
    return fieldErrors[_fieldKey(group, argument)];
  }

  bool get hasDraftChanges =>
      dirtyFieldKeys.isNotEmpty || recalculateSchedule.value;

  String get currentConfig => _loadedConfig;

  String get currentTask => _loadedTask;

  List<String> get scopeScripts => _scopeScripts;

  void updateScopeScripts(List<String> scopeScripts, {String config = ''}) {
    _scopeScripts = _normalizeScope(scopeScripts, config);
    scopeScriptCount.value = _scopeScripts.isEmpty ? 1 : _scopeScripts.length;
  }

  Future<void> discardDraftChanges() async {
    recalculateSchedule.value = false;
    _appliedSchedules.clear();
    for (final entry in groupsData.value.entries) {
      for (final member in entry.value.members.cast<ArgumentModel>()) {
        final key = _fieldKey(entry.key, member.title);
        if (_originalValues.containsKey(key)) {
          member.value = _originalValues[key];
        }
      }
    }
    dirtyFieldKeys.clear();
    fieldErrors.clear();
    groups.refresh();
    groupsData.refresh();
  }

  Future<bool> saveDraftChanges() async {
    if (isSavingDraft.value ||
        !isDraftMode.value ||
        _loadedConfig.isEmpty ||
        _loadedTask.isEmpty) {
      return false;
    }
    final errors = _collectValidationErrors();
    fieldErrors
      ..clear()
      ..addAll(errors);
    fieldErrors.refresh();
    if (errors.isNotEmpty) {
      return false;
    }
    if (!hasDraftChanges) {
      return true;
    }

    final generation = _loadGeneration;
    isSavingDraft.value = true;
    var allSuccess = true;
    final targets = _saveArgumentOverride == null
        ? (_scopeScripts.isEmpty ? [_loadedConfig] : _scopeScripts)
        : [_loadedConfig];
    final savedKeys = <String>{};
    final inactive = <String, ArgumentModel>{};
    try {
      final keys = dirtyFieldKeys.toList();
      final schedulerKeys = timingRule == null
          ? <String>[]
          : keys.where((key) => key.startsWith('$schedulerGroup::')).toList();
      keys.removeWhere(schedulerKeys.contains);
      final startKey = _fieldKey(schedulerGroup, 'idle_start_minutes');
      final stopKey = _fieldKey(schedulerGroup, 'idle_stop_minutes');
      if (keys.contains(startKey) && keys.contains(stopKey)) {
        final previousStart =
            int.tryParse(_originalValues[startKey].toString()) ?? 15;
        final nextStop =
            int.tryParse(
              findArgument(
                schedulerGroup,
                'idle_stop_minutes',
              )!.value.toString(),
            ) ??
            5;
        keys.remove(startKey);
        keys.remove(stopKey);
        keys.insertAll(
          0,
          nextStop >= previousStart ? [startKey, stopKey] : [stopKey, startKey],
        );
      }
      for (final key in keys) {
        final field = _decodeFieldKey(key);
        final model = findArgument(field.group, field.argument);
        if (model == null) {
          continue;
        }
        if (_isTimingOption(key) && !isArgumentVisible(field.group, model)) {
          inactive[key] = model;
          continue;
        }
        var fieldSuccess = true;
        for (final config in targets) {
          final ret = await _persistArgument(
            config: config,
            task: model.source?.$1 ?? _loadedTask,
            group: model.source?.$2 ?? field.group,
            argument: field.argument,
            type: model.type,
            value: model.value,
          );
          if (generation != _loadGeneration) return false;
          fieldSuccess = ret && fieldSuccess;
        }
        allSuccess = fieldSuccess && allSuccess;
        if (fieldSuccess) {
          _originalValues[key] = model.value;
          savedKeys.add(key);
        }
      }
      if ((schedulerKeys.isNotEmpty || recalculateSchedule.value) &&
          (allSuccess || !hasPendingTimingOptions)) {
        final saved = await _saveSchedule(generation, schedulerKeys);
        if (generation != _loadGeneration) return false;
        if (saved) savedKeys.addAll(schedulerKeys);
        allSuccess = allSuccess && saved;
      }
      if (allSuccess && inactive.isNotEmpty) {
        for (final entry in inactive.entries) {
          entry.value.value = _originalValues[entry.key];
        }
        savedKeys.addAll(inactive.keys);
        groupsData.refresh();
      }
      if (savedKeys.isNotEmpty) {
        dirtyFieldKeys.removeAll(savedKeys);
      }
      dirtyFieldKeys.refresh();
      return allSuccess;
    } finally {
      isSavingDraft.value = false;
    }
  }

  String? validateArgument(ArgumentModel model, dynamic value) {
    final current = value?.toString() ?? '';
    return switch (model.type) {
      'meta_demon_bosses' => MetaDemonBossesEditor.validate(value),
      'integer' => _validateInteger(model, current),
      'number' => _validateNumber(model, current),
      'date_time' =>
        _dateTimePattern.hasMatch(current) ? null : I18n.argsInvalidDateTime.tr,
      'time' => _timePattern.hasMatch(current) ? null : I18n.argsInvalidTime.tr,
      'time_delta' =>
        _timeDeltaPattern.hasMatch(current)
            ? null
            : I18n.argsInvalidTimeDelta.tr,
      'enum' => _validateEnum(model, current),
      _ => null,
    };
  }

  Map<String, String> _collectValidationErrors() {
    final errors = <String, String>{};
    for (final entry in groupsData.value.entries) {
      for (final model in entry.value.members.cast<ArgumentModel>()) {
        if (!isArgumentVisible(entry.key, model)) continue;
        final error = validateArgument(model, model.value);
        if (error != null && error.isNotEmpty) {
          errors[_fieldKey(entry.key, model.title)] = error;
        }
      }
    }
    final mode = findArgument(schedulerGroup, 'execution_mode')?.value;
    if (mode == '闲时执行') {
      final start = int.tryParse(
        findArgument(schedulerGroup, 'idle_start_minutes')?.value.toString() ??
            '',
      );
      final stop = int.tryParse(
        findArgument(schedulerGroup, 'idle_stop_minutes')?.value.toString() ??
            '',
      );
      if (start != null && stop != null && start <= stop) {
        errors[_fieldKey(schedulerGroup, 'idle_start_minutes')] =
            '开始余量 Y 必须大于让位余量 X';
      }
    }
    return errors;
  }

  Future<bool> _persistArgument({
    required String config,
    required String task,
    required String group,
    required String argument,
    required String type,
    required dynamic value,
  }) async {
    if (_saveArgumentOverride != null) {
      return _saveArgumentOverride!(config, task, group, argument, type, value);
    }
    return setArgument(config, task, group, argument, type, value);
  }

  List<String> _normalizeScope(List<String> raw, String config) {
    final result =
        raw
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    if (config.isNotEmpty && !result.contains(config)) {
      result.insert(0, config);
    }
    return result;
  }

  void _snapshotOriginalValues() {
    for (final entry in groupsData.value.entries) {
      for (final model in entry.value.members.cast<ArgumentModel>()) {
        _originalValues[_fieldKey(entry.key, model.title)] = model.value;
      }
    }
  }

  bool _isEqualValue(dynamic left, dynamic right) {
    return left?.toString() == right?.toString();
  }

  String _fieldKey(String group, String argument) {
    return '$group::$argument';
  }

  _FieldDescriptor _decodeFieldKey(String value) {
    final parts = value.split('::');
    return _FieldDescriptor(
      group: parts.first,
      argument: parts.length > 1 ? parts[1] : '',
    );
  }

  String? _validateEnum(ArgumentModel model, String value) {
    final options = model.enumEnum ?? const <String>[];
    if (options.isEmpty || options.contains(value)) {
      return null;
    }
    return I18n.argsInvalidEnum.tr;
  }

  String? _validateInteger(ArgumentModel model, String value) {
    final parsed = int.tryParse(value);
    if (parsed == null) {
      return I18n.argsInvalidInteger.tr;
    }
    final minimum = _numValue(model.minimum);
    if (minimum != null && parsed < minimum) {
      return '${I18n.argsMinValue.tr} $minimum';
    }
    final maximum = _numValue(model.maximum);
    if (maximum != null && parsed > maximum) {
      return '${I18n.argsMaxValue.tr} $maximum';
    }
    return null;
  }

  String? _validateNumber(ArgumentModel model, String value) {
    final parsed = num.tryParse(value);
    if (parsed == null) {
      return I18n.argsInvalidNumber.tr;
    }
    final minimum = _numValue(model.minimum);
    if (minimum != null && parsed < minimum) {
      return '${I18n.argsMinValue.tr} $minimum';
    }
    final maximum = _numValue(model.maximum);
    if (maximum != null && parsed > maximum) {
      return '${I18n.argsMaxValue.tr} $maximum';
    }
    return null;
  }

  num? _numValue(dynamic value) {
    if (value == null) {
      return null;
    }
    if (value is num) {
      return value;
    }
    return num.tryParse(value.toString());
  }
}

class GroupsModel {
  final String groupName;
  List<dynamic> members;

  GroupsModel({required this.groupName, required this.members});

  String getGroupName() => groupName;
}

class ArgumentModel {
  final String title;
  final SettingSource? source;
  dynamic value;
  final String type;
  final String? description;
  final List<String>? enumEnum;
  final dynamic minimum;
  final dynamic maximum;
  final dynamic defaultValue;
  final List<String> executionModes;
  final List<String> timingRules;
  final String? ruleHint;
  final bool canRecalculate;
  String? planReason;

  ArgumentModel(
    this.enumEnum,
    this.minimum,
    this.maximum,
    this.defaultValue,
    this.description, {
    required this.title,
    required this.value,
    required this.type,
    this.executionModes = const [],
    this.timingRules = const [],
    this.ruleHint,
    this.canRecalculate = true,
    this.planReason,
    this.source,
  });

  factory ArgumentModel.fromJson(
    Map<String, dynamic> json, {
    SettingSource? source,
  }) {
    return ArgumentModel(
      List<String>.from(json['enumEnum']?.map((item) => item) ?? []),
      json['minimum'],
      json['maximum'],
      json['defaultValue'],
      json['description'],
      title: json['name'] as String,
      source: source,
      value: json['value'],
      type: json['type'] as String,
      executionModes: List<String>.from(json['execution_modes'] ?? const []),
      timingRules: List<String>.from(json['timing_rules'] ?? const []),
      canRecalculate: json['can_recalculate'] as bool? ?? true,
      ruleHint: json['rule_hint'] as String?,
      planReason: json['plan_reason'] as String?,
    );
  }

  set setValue(dynamic newValue) => value = newValue;
}

class _FieldDescriptor {
  const _FieldDescriptor({required this.group, required this.argument});

  final String group;
  final String argument;
}
