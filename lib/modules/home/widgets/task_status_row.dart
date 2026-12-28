import 'dart:async';
import 'glass.dart';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/args/index.dart';
import 'package:oasx/modules/common/models/config_drag_payload.dart';
import 'package:oasx/modules/common/widgets/drag_copy_feedback.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/widgets/split_scroll_row.dart';
import 'package:oasx/modules/home/widgets/task_status_swipe_container.dart';
import 'package:oasx/translation/i18n_content.dart';

part 'task_status_row_parts.dart';

/// Describes one task row rendered inside the overview task list.
class TaskStatusViewData {
  const TaskStatusViewData({
    required this.rowId,
    required this.name,
    required this.type,
    this.timeText = '',
    this.idleStatus = '',
    this.manual = false,
  });

  final String rowId;
  final String name;
  final TaskStatusType type;
  final String timeText;
  final String idleStatus;
  final bool manual;
  bool get schedulable => supportsTaskScheduling(name);
}

/// Defines the three task states rendered in the overview tab.
enum TaskStatusType { running, pending, waiting }

/// Renders one swipe-to-disable task row for the overview tab.
class TaskStatusRow extends StatelessWidget {
  const TaskStatusRow({
    super.key,
    required this.controller,
    required this.sourceScriptName,
    this.compact = false,
    required this.task,
    required this.canQuickSchedule,
    required this.quickScheduleLocked,
    required this.onSetNextRun,
    required this.onQuickRun,
    required this.onQuickWait,
    required this.onEditTask,
    required this.onDisableTask,
    required this.onDismissed,
    required this.dragEnabled,
    required this.swipeEnabled,
    required this.activeDragPayload,
  });

  final HomeDashboardController controller;
  final String sourceScriptName;
  final bool compact;
  final TaskStatusViewData task;
  final bool canQuickSchedule;
  final bool quickScheduleLocked;
  final Future<void> Function(String taskName, String nextRun) onSetNextRun;
  final Future<void> Function(String taskName) onQuickRun;
  final Future<void> Function(String taskName) onQuickWait;
  final Future<void> Function(String taskName) onEditTask;
  final Future<bool> Function(String taskName) onDisableTask;
  final ValueChanged<String> onDismissed;
  final bool dragEnabled;
  final bool swipeEnabled;
  final ConfigDragPayload? activeDragPayload;
  static const double _actionExtent = 132;

  @override
  Widget build(BuildContext context) {
    final rowBackground = _rowBackground(context);
    return TaskStatusSwipeContainer(
      enabled: task.schedulable && swipeEnabled,
      onConfirmDismiss: () => onDisableTask(task.name),
      onDismissed: () => onDismissed(task.rowId),
      child: compact
          ? _compact(context)
          : DecoratedBox(
              decoration: BoxDecoration(
                color: _foregroundColor(context, rowBackground),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _borderColor(context)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: SplitScrollRow(
                  minHeight: 40,
                  trailingExtent: task.schedulable ? _actionExtent : 44,
                  trailingBackgroundColor: rowBackground,
                  trailing: _TaskActionBar(
                    showQuickActions: task.schedulable,
                    onQuickRun: !quickScheduleLocked && canQuickSchedule
                        ? () => onQuickRun(task.name)
                        : null,
                    onQuickWait: !quickScheduleLocked && canQuickSchedule
                        ? () => onQuickWait(task.name)
                        : null,
                    onEditTask: () => onEditTask(task.name),
                  ),
                  leading: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _TaskTypeIcon(type: task.type),
                      const SizedBox(width: 10),
                      _TaskMeta(
                        controller: controller,
                        sourceScriptName: sourceScriptName,
                        task: task,
                        onSetNextRun: onSetNextRun,
                        dragEnabled: dragEnabled,
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _compact(BuildContext context) {
    final active = task.type == TaskStatusType.running;
    final pending = task.type == TaskStatusType.pending;
    final quick = canQuickSchedule && !quickScheduleLocked;
    final show = task.schedulable && !task.idleStatus.startsWith('闲时');
    final detail = task.idleStatus.isNotEmpty;
    final time = DateTime.tryParse(task.timeText);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color:
            active ||
                activeDragPayload?.matchesTask(sourceScriptName, task.name) ==
                    true
            ? Theme.of(context).colorScheme.surface.withValues(alpha: .73)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => onEditTask(task.name),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: active ? ink : muted(context).withValues(alpha: .10),
                  ),
                  child: Icon(
                    taskIcon(task.name.tr),
                    color: active
                        ? Colors.white
                        : pending
                        ? Colors.deepOrange
                        : muted(context),
                    size: 15,
                  ),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Tooltip(
                    message: [
                      task.name.tr,
                      task.idleStatus,
                      task.timeText,
                    ].where((v) => v.isNotEmpty).join('  '),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Theme(
                        data: Theme.of(context).copyWith(
                          textTheme: Theme.of(context).textTheme.copyWith(
                            labelLarge: Theme.of(context).textTheme.labelLarge!
                                .copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurface,
                                ),
                            labelMedium: Theme.of(context)
                                .textTheme
                                .labelMedium!
                                .copyWith(
                                  fontSize: 11,
                                  color: pending
                                      ? Colors.deepOrange
                                      : muted(context),
                                ),
                          ),
                        ),
                        child: _TaskMeta(
                          showTime: false,
                          controller: controller,
                          sourceScriptName: sourceScriptName,
                          task: task,
                          onSetNextRun: onSetNextRun,
                          dragEnabled: dragEnabled,
                        ),
                      ),
                    ),
                  ),
                ),
                if (!active &&
                    !pending &&
                    !detail &&
                    task.schedulable &&
                    task.timeText.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(right: 5),
                    child: Tooltip(
                      message: task.timeText,
                      child: DateTimePicker(
                        value: task.timeText,
                        displayText:
                            time?.toLocal().toString().substring(11, 16) ??
                            task.timeText,
                        notHoverStyle: TextStyle(
                          fontSize: 11,
                          color: muted(context),
                        ),
                        hoverStyle: TextStyle(
                          fontSize: 11,
                          color: accent(context),
                        ),
                        onChange: (value) =>
                            unawaited(onSetNextRun(task.name, value)),
                      ),
                    ),
                  ),
                if ((active || pending) && !detail)
                  Text(
                    active ? '执行中' : '排队',
                    style: TextStyle(
                      fontSize: 11,
                      color: active ? mint : Colors.deepOrange,
                    ),
                  ),
                if (show)
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      color: Theme.of(
                        context,
                      ).colorScheme.surface.withValues(alpha: .33),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GIcon(
                          Icons.bolt_rounded,
                          I18n.homeQuickRun.tr,
                          quick ? () => onQuickRun(task.name) : null,
                          size: 25,
                          color: accent(context),
                        ),
                        GIcon(
                          Icons.schedule_rounded,
                          I18n.homeQuickWait.tr,
                          quick ? () => onQuickWait(task.name) : null,
                          size: 25,
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Resolves the row background by task bucket.
  Color _rowBackground(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (task.type) {
      TaskStatusType.running => scheme.tertiaryContainer.withValues(
        alpha: 0.24,
      ),
      TaskStatusType.pending => scheme.secondaryContainer.withValues(
        alpha: 0.2,
      ),
      TaskStatusType.waiting => scheme.surfaceContainerHigh,
    };
  }

  /// Resolves the highlighted foreground color during drag-copy sessions.
  Color _foregroundColor(BuildContext context, Color fallback) {
    final isDraggingTask =
        activeDragPayload?.matchesTask(sourceScriptName, task.name) ?? false;
    if (!isDraggingTask) {
      return fallback;
    }
    return Theme.of(
      context,
    ).colorScheme.primaryContainer.withValues(alpha: 0.42);
  }

  /// Resolves the row border tint by task bucket.
  Color _borderColor(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return switch (task.type) {
      TaskStatusType.running => Colors.green.withValues(alpha: 0.28),
      TaskStatusType.pending => Colors.orange.withValues(alpha: 0.3),
      TaskStatusType.waiting => scheme.outlineVariant.withValues(alpha: 0.7),
    };
  }
}
