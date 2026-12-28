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
      _syncTextController();
      final c = Theme.of(context).colorScheme;
      final group = widget.getGroupName();
      final copy = _argumentCopy(_argsController, group, model);
      final dirty = _argsController.isFieldDirty(group, model.title);
      final form = _buildFormSection();
      final label = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dirty)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(Icons.circle, size: 6, color: c.primary),
                ),
              Flexible(
                child: SelectableText(
                  copy.label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: c.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                ),
              ),
              if (copy.help.isNotEmpty)
                Semantics(
                  label: '查看${copy.label}的说明',
                  child: IconButton(
                    key: ValueKey('argument-help-$group-${model.title}'),
                    icon: Icon(
                      Icons.help_outline_rounded,
                      size: 15,
                      color: c.onSurfaceVariant.withValues(alpha: .72),
                    ),
                    style: IconButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size.square(26),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () =>
                        _ArgumentHelp.open(context, copy.label, copy.help),
                  ),
                ),
            ],
          ),
          if (copy.live)
            Text(
              copy.help,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: c.onSurfaceVariant),
            ),
        ],
      );
      return _ArgumentHelp(
        help: copy.help,
        child: Material(
          type: MaterialType.transparency,
          child: _ArgumentSurface(
            dirty: dirty,
            child: LayoutBuilder(
              builder: (context, box) {
                final wide =
                    box.maxWidth >=
                        MediaQuery.textScalerOf(context).scale(398) &&
                    model.type != 'meta_demon_bosses' &&
                    model.type != 'multi_line' &&
                    !WantedCooperationSelection.supports(group, model);
                if (!wide) {
                  if (model.type == 'boolean') {
                    return Row(
                      children: [
                        Expanded(child: label),
                        form,
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [label, const SizedBox(height: 5), form],
                  );
                }
                return Row(
                  children: [
                    Expanded(flex: 5, child: label),
                    const SizedBox(width: 16),
                    Expanded(flex: 6, child: form),
                  ],
                );
              },
            ),
          ),
        ),
      );
    });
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
      ).alignment(Alignment.centerRight),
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
        borderRadius: BorderRadius.circular(16),
        dropdownColor: Theme.of(context).colorScheme.surface,
        decoration: InputDecoration(errorText: errorText),
        items: model.enumEnum!
            .map<DropdownMenuItem<String>>(
              (e) => DropdownMenuItem(
                value: e.toString(),
                child: Text(
                  e.toString().tr,
                  style: Theme.of(context).textTheme.bodyMedium,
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
                  style: Theme.of(context).textTheme.bodyMedium,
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
      style: Theme.of(context).textTheme.bodyMedium,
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
            if (model.type == 'time' ||
                model.type == 'time_delta' ||
                model.type == 'date_time')
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(
                    context,
                  ).colorScheme.surface.withValues(alpha: .8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      model.type == 'date_time'
                          ? Icons.calendar_today_rounded
                          : Icons.schedule_rounded,
                      size: 15,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: picker),
                  ],
                ),
              )
            else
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
