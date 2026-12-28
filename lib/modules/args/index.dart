library args;

import 'dart:async';
import 'dart:convert';

import 'package:expansion_tile_group/expansion_tile_group.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_pickers/pickers.dart';
import 'package:flutter_pickers/style/default_style.dart';
import 'package:flutter_pickers/time_picker/model/date_mode.dart';
import 'package:flutter_pickers/time_picker/model/pduration.dart';
import 'package:flutter_pickers/time_picker/model/suffix.dart';
import 'package:get/get.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/modules/args/settings_layout.dart';
import 'package:oasx/modules/common/models/config_drag_payload.dart';
import 'package:oasx/modules/common/widgets/drag_copy_feedback.dart';
import 'package:oasx/service/websocket_service.dart';
import 'package:oasx/utils/platform_utils.dart';
import 'package:styled_widget/styled_widget.dart';

import '../../translation/i18n_content.dart';

export 'settings_layout.dart';

part 'widgets/group_view.dart';
part 'widgets/date_time_picker.dart';
part 'widgets/time_delta_picker.dart';
part 'widgets/time_picker.dart';
part 'widgets/argument_view.dart';
part 'widgets/argument_help.dart';
part 'widgets/argument_view_actions.dart';
part 'widgets/wanted_cooperation_selection.dart';
part 'widgets/meta_demon_bosses.dart';
part 'controllers/args_controller.dart';
part 'controllers/schedule_draft.dart';

typedef SetArgumentCallback =
    void Function(
      String? config,
      String? task,
      String group,
      String argument,
      String type,
      dynamic value,
    );

typedef SaveArgumentCallback =
    Future<bool> Function(
      String config,
      String task,
      String group,
      String argument,
      String type,
      dynamic value,
    );

class Args extends StatelessWidget {
  const Args({
    Key? key,
    this.scriptName,
    this.taskName,
    this.groupDraggable = true,
    this.query = '',
    this.stagingMode = false,
    this.lockImmediateScheduling = false,
    this.activeDragPayload,
    this.groupDragPayloadBuilder,
    this.onGroupDragStarted,
    this.onGroupDragEnded,
    this.setArgumentOverride,
    this.onCancel,
  }) : super(key: key);

  final String? scriptName;
  final String? taskName;
  final String query;
  bool _matches(String group, ArgumentModel item) {
    final text = query.trim().toLowerCase();
    if (text.isEmpty) return true;
    final copy = _argumentCopy(Get.find<ArgsController>(), group, item);
    return [
      copy.label,
      copy.help,
      group,
      group.tr,
      item.title,
      item.title.tr,
    ].any((s) => s.toLowerCase().contains(text));
  }

  final bool groupDraggable;
  final bool stagingMode;
  final bool lockImmediateScheduling;
  final ConfigDragPayload? activeDragPayload;
  final ConfigDragPayload Function(String groupName)? groupDragPayloadBuilder;
  final ValueChanged<ConfigDragPayload>? onGroupDragStarted;
  final VoidCallback? onGroupDragEnded;
  final SetArgumentCallback? setArgumentOverride;
  final Future<void> Function()? onCancel;

  @override
  Widget build(BuildContext context) {
    return GetX<ArgsController>(
      builder: (controller) {
        final selectedScript = (scriptName ?? Get.parameters['script'] ?? '')
            .trim();
        final selectedTask = (taskName ?? Get.parameters['task'] ?? '').trim();
        final groups = controller.groupsData.value;
        final groupNames = controller.groupsName.value
            .where(
              (name) =>
                  groups.containsKey(name) &&
                  groups[name]!.members.cast<ArgumentModel>().any(
                    (item) =>
                        controller.isArgumentVisible(name, item) &&
                        _matches(name, item),
                  ),
            )
            .toList();
        final content = LayoutBuilder(
          builder: (context, constraints) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(0, 0, 8, 10),
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: constraints.maxWidth - 8),
                // The group wrapper regenerates internal GlobalKeys on updates,
                // disposing focused inputs. Tiles expand independently here.
                child: Column(
                  spacing: 10,
                  children: query.isNotEmpty && groupNames.isEmpty
                      ? [
                          const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text("没有匹配的参数"),
                          ),
                        ]
                      : groupNames
                            .map(
                              (name) => ExpansionTileItem(
                                key: ValueKey<String>(
                                  'args-group-$selectedScript-$selectedTask-$name',
                                ),
                                initiallyExpanded: true,
                                isHasTopBorder: false,
                                isHasBottomBorder: false,
                                backgroundColor: _groupBackgroundColor(
                                  context,
                                  selectedScript,
                                  selectedTask,
                                  name,
                                ),
                                borderRadius: const BorderRadius.all(
                                  Radius.circular(18),
                                ),
                                title:
                                    <Widget>[
                                      if (groupDraggable)
                                        _buildGroupDragHandle(
                                          context,
                                          selectedScript,
                                          selectedTask,
                                          name,
                                        ),
                                      Flexible(
                                        child: Text(
                                          name.tr,
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall
                                              ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.primary,
                                              ),
                                        ),
                                      ),
                                    ].toRow(
                                      mainAxisAlignment:
                                          MainAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                    ),
                                children: _children(
                                  groupName: name,
                                  selectedScript: selectedScript,
                                  selectedTask: selectedTask,
                                ),
                              ),
                            )
                            .toList(),
                ),
              ),
            );
          },
        );
        if (!stagingMode) {
          return content;
        }
        return Column(
          children: [
            Expanded(
              child: AbsorbPointer(
                absorbing: controller.isSavingDraft.value,
                child: content,
              ),
            ),
            ArgsDraftBar(
              scriptName: selectedScript,
              taskName: selectedTask,
              onCancel: onCancel,
            ),
          ],
        );
      },
    );
  }

  List<Widget> _children({
    required String groupName,
    required String selectedScript,
    required String selectedTask,
  }) {
    final controller = Get.find<ArgsController>();
    final setArgument = setArgumentOverride ?? controller.setArgument;
    final groupsModel = controller.groupsData.value[groupName]!;
    final result = <Widget>[const SizedBox(height: 2)];
    final scheduler =
        groupName == ArgsController.schedulerGroup &&
        controller.timingRule != null;
    final indices = List<int>.generate(groupsModel.members.length, (i) => i);
    if (scheduler) {
      const first = [
        'enable',
        'execution_mode',
        'priority',
        'next_run',
        'timing_rule',
      ];
      int order(int i) {
        final index = first.indexOf(groupsModel.members[i].title);
        return index < 0 ? first.length + i : index;
      }

      indices.sort((a, b) => order(a).compareTo(order(b)));
    }
    for (final i in indices) {
      final member = groupsModel.members[i] as ArgumentModel;
      if (!controller.isArgumentVisible(groupName, member) ||
          !_matches(groupName, member)) {
        continue;
      }
      result.add(
        ArgumentView(
          key: ValueKey<String>(
            'args-$selectedScript-$selectedTask-$groupName-${member.title}',
          ),
          scriptName: scriptName,
          taskName: taskName,
          setArgument: setArgument,
          getGroupName: groupsModel.getGroupName,
          lockImmediateScheduling: lockImmediateScheduling,
          index: i,
        ),
      );
    }
    if (scheduler &&
        stagingMode &&
        !lockImmediateScheduling &&
        controller.isTimedSchedule) {
      result.add(
        Obx(() {
          final manual = controller.isFieldDirty(
            ArgsController.schedulerGroup,
            ArgsController.nextRunArg,
          );
          if (manual) {
            return TextButton(
              onPressed: () => controller.discardDraftField(
                ArgsController.schedulerGroup,
                ArgsController.nextRunArg,
              ),
              child: Text('schedule_undo_time'.tr),
            );
          }
          if (!controller.canRecalculate) return const SizedBox.shrink();
          if (controller.hasPendingTimingOptions) {
            return Text('schedule_external_time'.tr);
          }
          final recalculate = controller.recalculateSchedule.value;
          return Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton.icon(
                icon: Icon(recalculate ? Icons.undo : Icons.update),
                onPressed: controller.toggleRecalculation,
                label: Text(
                  recalculate
                      ? 'schedule_undo_recalculate'.tr
                      : 'schedule_recalculate'.tr,
                ),
              ),
              Text(recalculate ? 'schedule_on_save'.tr : 'schedule_keep'.tr),
            ],
          );
        }),
      );
    }
    return result;
  }

  Color _groupBackgroundColor(
    BuildContext context,
    String selectedScript,
    String selectedTask,
    String groupName,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Color.alphaBlend(
      scheme.primary.withValues(alpha: .045),
      scheme.surface,
    );
  }

  Widget _buildGroupDragHandle(
    BuildContext context,
    String selectedScript,
    String selectedTask,
    String groupName,
  ) {
    final payload = groupDragPayloadBuilder?.call(groupName);
    if (payload == null) {
      return const Icon(Icons.drag_indicator_outlined);
    }
    return Draggable<ConfigDragPayload>(
      data: payload,
      feedback: DragCopyFeedback(label: payload.displayLabel),
      onDragStarted: () => onGroupDragStarted?.call(payload),
      onDragCompleted: () => onGroupDragEnded?.call(),
      onDraggableCanceled: (_, __) => onGroupDragEnded?.call(),
      onDragEnd: (_) => onGroupDragEnded?.call(),
      child: const Icon(Icons.drag_indicator_outlined),
    );
  }
}

class ArgsDraftBar extends StatelessWidget {
  const ArgsDraftBar({
    super.key,
    required this.scriptName,
    required this.taskName,
    this.onCancel,
  });

  final String scriptName;
  final String taskName;
  final Future<void> Function()? onCancel;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final controller = Get.find<ArgsController>();
      final dirtyCount =
          controller.dirtyFieldKeys.length +
          (controller.recalculateSchedule.value ? 1 : 0);
      final scopeCount = controller.scopeScriptCount.value;
      final pendingCount = dirtyCount * scopeCount;
      return DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface.withValues(alpha: .78),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: Theme.of(context).colorScheme.primary.withValues(alpha: .12),
          ),
        ),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              '${I18n.argsDraftDirty.tr}: $pendingCount',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: controller.isSavingDraft.value
                      ? null
                      : () async {
                          await controller.discardDraftChanges();
                          await onCancel?.call();
                        },
                  child: Text(I18n.cancel.tr),
                ),
                FilledButton.icon(
                  onPressed: controller.isSavingDraft.value || dirtyCount == 0
                      ? null
                      : () async {
                          final ret = await controller.saveDraftChanges();
                          if (ret) {
                            final localizedTaskName = taskName.tr;
                            final contextText = scriptName.isEmpty
                                ? localizedTaskName
                                : '$scriptName / $localizedTaskName';
                            Get.snackbar(I18n.settingSaved.tr, contextText);
                            return;
                          }
                          Get.snackbar(
                            I18n.error.tr,
                            controller.fieldErrors.isEmpty
                                ? I18n.argsValidationFailed.tr
                                : controller.fieldErrors.values.join('\n'),
                          );
                        },
                  icon: controller.isSavingDraft.value
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(I18n.argsSaveChanges.tr),
                ),
              ],
            ),
          ],
        ).width(double.infinity).paddingAll(12),
      );
    });
  }
}
