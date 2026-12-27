part of args;

class ArgumentView extends StatefulWidget {
  const ArgumentView({
    required this.setArgument,
    required this.getGroupName,
    required this.index,
    this.lockImmediateScheduling = false,
    Key? key,
    this.scriptName,
    this.taskName,
  }) : super(key: key);

  final SetArgumentCallback setArgument;
  final String Function() getGroupName;
  final int index;
  final bool lockImmediateScheduling;
  final String? scriptName;
  final String? taskName;

  @override
  State<ArgumentView> createState() => _ArgumentViewState();
}

class _ArgumentViewState extends State<ArgumentView> {
  Timer? timer;
  bool landscape = true;
  late final TextEditingController _textController;
  late final FocusNode _focusNode;

  ArgumentModel get model {
    final controller = Get.find<ArgsController>();
    final groupsModel = controller.groupsData.value[widget.getGroupName()];
    return groupsModel!.members[widget.index];
  }

  ArgsController get _argsController => Get.find<ArgsController>();

  bool get _isProtectedImmediateScheduleField {
    return widget.lockImmediateScheduling &&
        ArgsController.isImmediateSchedulingField(
          widget.getGroupName(),
          model.title,
        );
  }

  @override
  void initState() {
    super.initState();
    _textController = TextEditingController(text: model.value.toString());
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    timer?.cancel();
    _textController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      landscape = MediaQuery.of(context).orientation == Orientation.landscape;
      _syncTextController();
      final title = _title();
      final form = _buildFormSection();
      if (landscape && model.type != 'meta_demon_bosses') {
        return LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth <
                MediaQuery.textScalerOf(context).scale(420)) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [title, form],
              ).padding(bottom: 8);
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: title),
                const SizedBox(width: 12),
                Expanded(child: form),
              ],
            ).padding(bottom: 8);
          },
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, form],
      ).padding(bottom: 8);
    });
  }

  Widget _title() {
    final group = model.source?.$2;
    var label = SettingsLayout.labels[(group, model.title)] ?? model.title;
    var description = switch ((group, model.title)) {
      ('team_flow', 'enable') || ('error', 'error_repeated') => null,
      ('emergency', 'friend_invitation') => 'settings_invitation_help',
      _ => model.description,
    };
    if (widget.getGroupName() == ArgsController.schedulerGroup) {
      if (model.title == 'enable') {
        label = 'scheduler_enable';
        description = 'scheduler_enable_help';
      } else if (_argsController.timingRule != null) {
        final rule = _argsController.timingRule!.value;
        if (model.title == 'server_update' && rule == '按间隔执行，跨日定时') {
          label = 'cross_day_time';
        }
        description = switch (model.title) {
          'timing_rule' =>
            model.ruleHint?.isNotEmpty == true
                ? model.ruleHint
                : model.description,
          'next_run' =>
            _argsController.isFieldDirty('scheduler', 'next_run')
                ? 'schedule_single_help'
                : model.planReason?.isNotEmpty == true
                ? model.planReason
                : 'next_run_help',
          'server_update' when description == 'weekly_override_time_help' =>
            description,
          'server_update' when rule == '按间隔执行，跨日定时' => 'cross_day_time_help',
          'server_update' when rule == '按天定时执行' => 'server_update_help',
          _ => description,
        };
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          widget.getGroupName() == 'lineup_config'
              ? (MetaDemonBossesEditor.fieldLabels[model.title] ??
                    model.title.tr)
              : label.tr,
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if (description != null && description.isNotEmpty)
          SelectableText(
            description.tr,
            style: Theme.of(context).textTheme.bodySmall,
          ).padding(top: 4),
      ],
    );
  }

  Widget _buildFormSection() {
    final errorText = _argsController.fieldError(
      widget.getGroupName(),
      model.title,
    );
    final isLocked = _isProtectedImmediateScheduleField;
    if (widget.getGroupName() == ArgsController.schedulerGroup &&
        model.title == 'timing_rule' &&
        (model.enumEnum?.length ?? 0) <= 1) {
      return _buildPicker(Text(model.value.toString().tr), errorText);
    }
    if (WantedCooperationSelection.supports(widget.getGroupName(), model)) {
      return _buildPicker(
        _buildWantedCooperationSelection(),
        errorText,
        enabled: !isLocked,
      );
    }
    final child = switch (model.type) {
      'meta_demon_bosses' => _buildPicker(
        MetaDemonBossesEditor(
          value: model.value,
          onChanged: (value) =>
              _applyValue(value, 'meta_demon_bosses', useSetState: true),
        ),
        errorText,
      ),
      'boolean' => Checkbox(
        value: model.value,
        onChanged: isLocked ? null : onCheckboxChanged,
      ).alignment(Alignment.centerLeft),
      'string' => _buildTextField(errorText: errorText, enabled: !isLocked),
      'multi_line' => _buildTextField(
        errorText: errorText,
        maxLines: null,
        enabled: !isLocked,
      ),
      'number' => _buildTextField(
        errorText: errorText,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[-0-9.]'))],
        onChanged: _scheduleNumberChange,
        enabled: !isLocked,
      ),
      'integer' => _buildTextField(
        errorText: errorText,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[-0-9]'))],
        onChanged: _scheduleIntegerChange,
        enabled: !isLocked,
      ),
      'enum' => DropdownButtonFormField<String>(
        initialValue: model.value.toString(),
        isExpanded: true,
        menuMaxHeight: Get.height * 0.5,
        decoration: InputDecoration(errorText: errorText),
        items: model.enumEnum!
            .map<DropdownMenuItem<String>>(
              (e) => DropdownMenuItem(
                value: e.toString(),
                child: Text(
                  e.toString().tr,
                  style: Theme.of(context).textTheme.bodyLarge,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            )
            .toList(),
        selectedItemBuilder: (context) => model.enumEnum!
            .map<Widget>(
              (e) => Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  e.toString().tr,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            )
            .toList(),
        onChanged: isLocked ? null : onEnumChanged,
      ),
      'date_time' => _buildPicker(
        DateTimePicker(value: model.value, onChange: onDateTimeChanged),
        errorText,
        enabled: !isLocked,
      ),
      'time_delta' => _buildPicker(
        TimeDeltaPicker(
          value: ensureTimeDeltaString(model.value),
          onChange: onTimeDeltaChanged,
        ),
        errorText,
        enabled: !isLocked,
      ),
      'time' => _buildPicker(
        TimePicker(value: model.value, onChange: onTimeChanged),
        errorText,
        enabled: !isLocked,
      ),
      _ => Text(model.value.toString()),
    };
    return child;
  }

  Widget _buildWantedCooperationSelection() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth < 280 ? constraints.maxWidth : 140.0;
        return Wrap(
          children: [
            for (final reward in WantedCooperationReward.values)
              SizedBox(
                width: width,
                child: CheckboxListTile(
                  key: ValueKey('wanted-cooperation-${reward.name}'),
                  value: WantedCooperationSelection.contains(
                    model.value.toString(),
                    reward,
                  ),
                  title: Text(reward.label.tr),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  onChanged: (selected) => onEnumChanged(
                    WantedCooperationSelection.toggle(
                      model.value.toString(),
                      reward,
                      selected ?? false,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTextField({
    required String? errorText,
    bool enabled = true,
    int? maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    ValueChanged<String>? onChanged,
  }) {
    final keyboardInset = MediaQuery.viewInsetsOf(context).bottom;
    final isSingleLine = maxLines == 1;
    return TextFormField(
      controller: _textController,
      focusNode: _focusNode,
      enabled: enabled,
      maxLines: maxLines,
      keyboardType: keyboardType,
      inputFormatters: inputFormatters,
      scrollPadding: EdgeInsets.only(
        left: 12,
        top: 12,
        right: 12,
        bottom: keyboardInset > 0 ? keyboardInset + 24 : 24,
      ),
      textInputAction: isSingleLine
          ? TextInputAction.done
          : TextInputAction.newline,
      decoration: InputDecoration(errorText: errorText),
      onTapOutside: PlatformUtils.isWeb ? null : (_) => _focusNode.unfocus(),
      onEditingComplete: PlatformUtils.isWeb
          ? null
          : (isSingleLine ? _focusNode.unfocus : null),
      onChanged: onChanged ?? _scheduleStringChange,
    );
  }

  Widget _buildPicker(Widget picker, String? errorText, {bool enabled = true}) {
    return IgnorePointer(
      ignoring: !enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            picker,
            if (errorText != null && errorText.isNotEmpty)
              Text(
                errorText,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.error,
                  fontSize: 12,
                ),
              ).padding(top: 4),
          ],
        ),
      ),
    );
  }

  void _syncTextController() {
    if (_focusNode.hasFocus) {
      return;
    }
    final nextValue = model.value.toString();
    if (_textController.text == nextValue) {
      return;
    }
    _textController.value = TextEditingValue(
      text: nextValue,
      selection: TextSelection.collapsed(offset: nextValue.length),
    );
  }

  void _scheduleStringChange(String value) {
    timer?.cancel();
    timer = Timer(
      const Duration(milliseconds: 150),
      () => onStringChanged(value),
    );
  }

  void _scheduleNumberChange(String value) {
    timer?.cancel();
    timer = Timer(
      const Duration(milliseconds: 150),
      () => onNumberChanged(value),
    );
  }

  void _scheduleIntegerChange(String value) {
    timer?.cancel();
    if (_argsController.isDraftMode.value &&
        widget.getGroupName() == ArgsController.schedulerGroup) {
      onIntegerChanged(value);
      return;
    }
    timer = Timer(
      const Duration(milliseconds: 150),
      () => onIntegerChanged(value),
    );
  }
}
