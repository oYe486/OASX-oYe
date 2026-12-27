part of args;

typedef ScheduleTargets =
    Future<List<String>> Function(String source, String task);

extension ScheduleDraft on ArgsController {
  String get executionMode =>
      findArgument(
        ArgsController.schedulerGroup,
        'execution_mode',
      )?.value?.toString() ??
      '定时执行';

  ArgumentModel? get timingRule =>
      findArgument(ArgsController.schedulerGroup, 'timing_rule');

  bool get previewsSchedule => timingRule != null && executionMode == '定时执行';

  // The planner reads these task-specific settings from the saved task.
  // Don't preview another group's unsaved value as if it were already active.
  bool _isTimingOption(String key) =>
      key == 'dokan_config::weekend_abyss_enable' ||
      key == 'frog_boss_config::before_end_frog' ||
      key.startsWith('guild_banquet_time::day_') ||
      key.startsWith('guild_banquet_time::run_time_');

  bool get hasPendingTimingOptions => dirtyFieldKeys.any(_isTimingOption);

  /// Hidden values stay in the draft when switching rules. Committing a
  /// different rule must not overwrite inactive settings in linked profiles.
  Map<String, dynamic> get scheduleChanges => {
    for (final field
        in groupsData.value[ArgsController.schedulerGroup]!.members
            .cast<ArgumentModel>())
      if (isFieldDirty(ArgsController.schedulerGroup, field.title) &&
          isArgumentVisible(ArgsController.schedulerGroup, field))
        field.title: field.value,
  };

  void toggleRecalculation() {
    if (!previewsSchedule ||
        hasPendingTimingOptions ||
        isSavingDraft.value ||
        isFieldDirty(
          ArgsController.schedulerGroup,
          ArgsController.nextRunArg,
        )) {
      return;
    }
    _appliedSchedules.clear();
    recalculateSchedule.toggle();
  }

  Future<bool> _saveSchedule(int generation, List<String> keys) async {
    const group = ArgsController.schedulerGroup;
    final changes = scheduleChanges;
    final recalculate = recalculateSchedule.value;
    if (changes.isNotEmpty || recalculate) {
      final targets =
          await _scheduleTargets?.call(_loadedConfig, _loadedTask) ??
          _scopeScripts;
      if (_loadGeneration != generation || targets.isEmpty) return false;
      final errors = <String>[];
      for (final config in targets) {
        // Keep successful plans on a partial failure. A retry must not
        // recalculate them a second time or draw a different random delay.
        if (_appliedSchedules.containsKey(config)) continue;
        final result = await ApiClient().planSchedule(
          config,
          _loadedTask,
          changes: changes,
          recalculate: recalculate,
          preview: false,
        );
        if (_loadGeneration != generation) return false;
        if (result.isSuccess && result.data != null) {
          _appliedSchedules[config] = result.data!;
        } else {
          errors.add('$config · ${result.error ?? '调度设置保存失败'}');
        }
      }
      if (errors.isNotEmpty) {
        fieldErrors[_fieldKey(group, 'timing_rule')] = errors.join('\n');
        return false;
      }
    }

    for (final key in keys) {
      final name = _decodeFieldKey(key).argument;
      if (changes.containsKey(name)) {
        _originalValues[key] = changes[name];
      } else {
        findArgument(group, name)?.value = _originalValues[key];
      }
    }
    final plan = _appliedSchedules[_loadedConfig];
    final next = findArgument(group, ArgsController.nextRunArg);
    if (plan?.nextRun != null && next != null) {
      next.value = plan!.nextRun;
      next.planReason = plan.reason;
      _originalValues[_fieldKey(group, next.title)] = next.value;
    }
    _appliedSchedules.clear();
    recalculateSchedule.value = false;
    groupsData.refresh();
    return true;
  }
}
