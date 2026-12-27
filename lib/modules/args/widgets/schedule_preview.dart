part of args;

/// Uses the backend planner, including task-specific windows. A preview is
/// never copied into next_run. The backend draws the delay only on apply.
class SchedulePreview extends StatefulWidget {
  const SchedulePreview({
    super.key,
    required this.script,
    required this.task,
    required this.changes,
    required this.recalculate,
    required this.editable,
  });

  final String script;
  final String task;
  final Map<String, dynamic> changes;
  final bool recalculate;
  final bool editable;

  @override
  State<SchedulePreview> createState() => _SchedulePreviewState();
}

class _SchedulePreviewState extends State<SchedulePreview> {
  Timer? _timer;
  int _generation = 0;
  ApiResult<SchedulePlan>? _result;

  @override
  void initState() {
    super.initState();
    _preview();
  }

  @override
  void didUpdateWidget(SchedulePreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.task != oldWidget.task ||
        widget.script != oldWidget.script ||
        widget.recalculate != oldWidget.recalculate ||
        !mapEquals(widget.changes, oldWidget.changes)) {
      _preview();
    }
  }

  void _preview() {
    _timer?.cancel();
    final generation = ++_generation;
    _result = null;
    _timer = Timer(const Duration(milliseconds: 280), () async {
      final result = await ApiClient().planSchedule(
        widget.script,
        widget.task,
        changes: widget.changes,
        recalculate: widget.recalculate,
        preview: true,
      );
      if (!mounted || generation != _generation) return;
      setState(() => _result = result);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = Get.find<ArgsController>();
    final manual = widget.changes.containsKey(ArgsController.nextRunArg);
    final plan = _result?.data;
    final first = plan?.nextRun;
    final last = plan?.latest;
    final error = _result?.error;
    final single = manual || widget.recalculate;
    final caption = manual
        ? 'schedule_explicit'
        : widget.recalculate
        ? 'schedule_on_save'
        : 'schedule_assume_complete';
    return Container(
      margin: const EdgeInsets.only(top: 4, bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: single
            ? theme.colorScheme.primaryContainer
            : theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              const Icon(Icons.schedule_outlined, size: 18),
              Text('schedule_preview'.tr, style: theme.textTheme.titleSmall),
              Text(caption.tr, style: theme.textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 8),
          if (_result == null)
            Text('schedule_preview_loading'.tr)
          else if (error != null)
            Text(error, style: TextStyle(color: theme.colorScheme.error))
          else ...[
            if (first != null)
              Text(
                last == null || last == first
                    ? first
                    : '$first ${'schedule_range_to'.tr} $last',
                style: theme.textTheme.titleMedium,
              ),
            if (plan?.reason.isNotEmpty == true)
              Text(plan!.reason, style: theme.textTheme.bodyMedium),
          ],
          if (widget.editable)
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (manual)
                  TextButton(
                    onPressed: () => controller.discardDraftField(
                      ArgsController.schedulerGroup,
                      ArgsController.nextRunArg,
                    ),
                    child: Text('schedule_undo_time'.tr),
                  )
                else if (widget.recalculate || plan?.canRecalculate == true)
                  TextButton.icon(
                    icon: Icon(widget.recalculate ? Icons.undo : Icons.update),
                    onPressed: controller.toggleRecalculation,
                    label: Text(
                      widget.recalculate
                          ? 'schedule_undo_recalculate'.tr
                          : 'schedule_recalculate'.tr,
                    ),
                  ),
                if (error != null)
                  TextButton(
                    onPressed: () => setState(_preview),
                    child: Text('schedule_retry_preview'.tr),
                  ),
                Text(
                  single ? 'schedule_replace'.tr : 'schedule_keep'.tr,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
        ],
      ),
    );
  }
}
