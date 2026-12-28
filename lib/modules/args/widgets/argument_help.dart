part of args;

/// Resolve the same localized label and help for the row, its tooltip and search.
({String label, String help, bool live}) _argumentCopy(
  ArgsController controller,
  String groupName,
  ArgumentModel model,
) {
  final group = model.source?.$2;
  var label = SettingsLayout.labels[(group, model.title)] ?? model.title;
  var description = switch ((group, model.title)) {
    ('team_flow', 'enable') || ('error', 'error_repeated') => null,
    ('emergency', 'friend_invitation') => 'settings_invitation_help',
    _ => model.description,
  };
  if (groupName == ArgsController.schedulerGroup) {
    if (model.title == 'enable') {
      label = 'scheduler_enable';
      description = 'scheduler_enable_help';
    } else if (controller.timingRule != null) {
      final rule = controller.timingRule!.value;
      if (model.title == 'server_update' && rule == '按间隔执行，跨日定时') {
        label = 'cross_day_time';
      }
      description = switch (model.title) {
        'timing_rule' =>
          model.ruleHint?.isNotEmpty == true
              ? model.ruleHint
              : model.description,
        'next_run' =>
          controller.isFieldDirty('scheduler', 'next_run')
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

  final name = groupName == 'lineup_config'
      ? MetaDemonBossesEditor.fieldLabels[model.title] ?? model.title.tr
      : label.tr;
  final help = description?.tr.trim() ?? '';
  // A computed plan reason or task-specific rule is live state. Keep it visible.
  final live =
      groupName == ArgsController.schedulerGroup &&
      help.isNotEmpty &&
      (model.title == 'next_run' &&
              (description == model.planReason ||
                  description == 'schedule_single_help') ||
          model.title == 'timing_rule' && description == model.ruleHint);
  return (label: name, help: help, live: live);
}

class _ArgumentHelp extends StatelessWidget {
  const _ArgumentHelp({required this.help, required this.child});
  final String help;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (help.isEmpty) return child;
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: help,
      waitDuration: const Duration(milliseconds: 420),
      showDuration: const Duration(seconds: 7),
      exitDuration: const Duration(milliseconds: 100),
      constraints: const BoxConstraints(maxWidth: 375),
      padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 15),
      margin: const EdgeInsets.symmetric(horizontal: 10),
      verticalOffset: 26,
      preferBelow: false,
      ignorePointer: true,
      textStyle: const TextStyle(
        fontSize: 13,
        height: 1.55,
        color: Colors.white,
        fontFamily: 'Microsoft YaHei',
      ),
      decoration: BoxDecoration(
        color: const Color(0xf2202941),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: scheme.inversePrimary.withValues(alpha: .38)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x29202b50),
            blurRadius: 16,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: child,
    );
  }

  static void open(BuildContext context, String title, String description) {
    Tooltip.dismissAllToolTips();
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          title,
          style: Theme.of(
            c,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        content: SizedBox(
          width: 430,
          child: SingleChildScrollView(
            child: SelectableText(
              description,
              style: const TextStyle(height: 1.65, fontSize: 14),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: Text(MaterialLocalizations.of(c).closeButtonLabel),
          ),
        ],
      ),
    );
  }
}

class _ArgumentSurface extends StatefulWidget {
  const _ArgumentSurface({required this.dirty, required this.child});
  final bool dirty;
  final Widget child;
  @override
  State<_ArgumentSurface> createState() => _ArgumentSurfaceState();
}

class _ArgumentSurfaceState extends State<_ArgumentSurface> {
  bool hovered = false;
  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return MouseRegion(
      onEnter: (_) => setState(() => hovered = true),
      onExit: (_) => setState(() => hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 130),
        constraints: const BoxConstraints(minHeight: 45),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(13),
          color: c.primary.withValues(
            alpha: hovered
                ? .085
                : widget.dirty
                ? .05
                : 0,
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
