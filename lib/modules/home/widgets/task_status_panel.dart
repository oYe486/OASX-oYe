import 'package:flutter/material.dart';
import 'glass.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/home/widgets/task_status_row.dart';
import 'package:oasx/translation/i18n_content.dart';

/// Renders the overview task list for the active config workbench.
class TaskStatusPanel extends StatefulWidget {
  const TaskStatusPanel({
    super.key,
    required this.controller,
    required this.scriptModel,
    this.category,
    this.addTask,
    this.bulkRun,
    this.bulkWait,
    required this.canQuickScheduleTask,
    required this.onSetNextRun,
    required this.onQuickRun,
    required this.onQuickWait,
    required this.onEditTask,
  });

  final HomeDashboardController controller;
  final ScriptModel scriptModel;
  final Set<String>? category;
  final VoidCallback? addTask, bulkRun, bulkWait;
  final bool Function(String taskName) canQuickScheduleTask;
  final Future<void> Function(String taskName, String nextRun) onSetNextRun;
  final Future<void> Function(String taskName) onQuickRun;
  final Future<void> Function(String taskName) onQuickWait;
  final Future<void> Function(String taskName) onEditTask;

  @override
  State<TaskStatusPanel> createState() => _TaskStatusPanelState();
}

class _TaskStatusPanelState extends State<TaskStatusPanel> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final Set<String> _hiddenTaskIds = <String>{};
  String _searchQuery = '';
  bool search = false;
  final collapsed = <String>{};

  @override
  void didUpdateWidget(covariant TaskStatusPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scriptModel.name == widget.scriptModel.name) {
      return;
    }
    _clearSearchState();
    _scrollTaskListToTop();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final dragPayload = widget.controller.activeDragPayload.value;
      final quickScheduleLocked = widget.controller.isBulkQuickScheduling;
      final rawTasks = _collectTasks(widget.scriptModel);
      _pruneHiddenTaskIds(rawTasks);
      final visibleTasks = rawTasks
          .where((task) => !_hiddenTaskIds.contains(task.rowId))
          .where((task) => widget.category?.contains(task.name) ?? true)
          .where(_matchesTaskQuery)
          .toList();
      if (widget.addTask != null) {
        return _enabled(context, visibleTasks, rawTasks.length);
      }
      return Column(
        children: [
          _buildSearchField(),
          const SizedBox(height: 12),
          Expanded(
            child: visibleTasks.isEmpty
                ? Center(child: Text(_emptyMessage))
                : ListView.separated(
                    key: const PageStorageKey<String>('home-task-status-list'),
                    controller: _scrollController,
                    padding: EdgeInsets.zero,
                    itemCount: visibleTasks.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final task = visibleTasks[index];
                      return TaskStatusRow(
                        key: ValueKey(task.rowId),
                        controller: widget.controller,
                        sourceScriptName: widget.scriptModel.name,
                        task: task,
                        canQuickSchedule:
                            (task.manual || task.idleStatus.isEmpty) &&
                            widget.canQuickScheduleTask(task.name),
                        quickScheduleLocked: quickScheduleLocked,
                        onSetNextRun: widget.onSetNextRun,
                        onQuickRun: widget.onQuickRun,
                        onQuickWait: widget.onQuickWait,
                        onEditTask: widget.onEditTask,
                        onDisableTask: _disableTask,
                        onDismissed: _markTaskHidden,
                        dragEnabled: widget.controller.canUseDesktopDragCopy,
                        swipeEnabled: !_isSwipeDisabled(task),
                        activeDragPayload: dragPayload,
                      );
                    },
                  ),
          ),
        ],
      );
    });
  }

  Widget _enabled(BuildContext c, List<TaskStatusViewData> tasks, int count) {
    const groups = ['执行中', '队列与待恢复', '定时任务', '手动任务', '闲时任务'];
    final model = widget.scriptModel;
    final locked = widget.controller.isBulkQuickScheduling;
    final canBulk =
        !locked &&
        widget.controller.quickSchedulableTaskNamesFor(model).isNotEmpty;
    int group(TaskStatusViewData t) {
      if (t.type == TaskStatusType.running) return 0;
      if (t.type == TaskStatusType.pending ||
          model.suspendedTaskList.any((s) => s['name'] == t.name)) {
        return 1;
      }
      if (t.manual) return 3;
      if (t.idleStatus.startsWith('闲时')) return 4;
      return 2;
    }

    return Glass(
      radius: 24,
      padding: const EdgeInsets.fromLTRB(9, 10, 6, 10),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 5, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '已启用任务  $count',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                GIcon(
                  search ? Icons.close : Icons.search_rounded,
                  search ? '收起搜索' : '搜索任务',
                  () => setState(() {
                    search = !search;
                    if (!search) _clearSearchState();
                  }),
                  size: 28,
                ),
                Glass(
                  flat: true,
                  radius: 18,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GIcon(
                        Icons.bolt_rounded,
                        I18n.homeQuickRunAll.tr,
                        canBulk ? widget.bulkRun : null,
                        size: 27,
                        color: accent(c),
                      ),
                      GIcon(
                        Icons.schedule_rounded,
                        I18n.homeQuickWaitAll.tr,
                        canBulk ? widget.bulkWait : null,
                        size: 27,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (search)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: _buildSearchField(),
            ),
          Expanded(
            child: tasks.isEmpty
                ? Center(child: Text(_emptyMessage))
                : Scrollbar(
                    controller: _scrollController,
                    child: ListView(
                      controller: _scrollController,
                      padding: const EdgeInsets.only(right: 6, bottom: 8),
                      children: [
                        for (int i = 0; i < groups.length; i++)
                          if (tasks.any((t) => group(t) == i)) ...[
                            InkWell(
                              onTap: () => setState(() {
                                if (!collapsed.add(groups[i])) {
                                  collapsed.remove(groups[i]);
                                }
                              }),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(6, 10, 4, 6),
                                child: Row(
                                  children: [
                                    Text(
                                      groups[i],
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: muted(c),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Icon(
                                      collapsed.contains(groups[i])
                                          ? Icons.chevron_right
                                          : Icons.expand_more,
                                      size: 16,
                                      color: muted(c),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (!collapsed.contains(groups[i]) ||
                                _searchQuery.isNotEmpty)
                              for (final task in tasks.where(
                                (t) => group(t) == i,
                              ))
                                TaskStatusRow(
                                  key: ValueKey(task.rowId),
                                  controller: widget.controller,
                                  sourceScriptName: model.name,
                                  task: task,
                                  compact: true,
                                  canQuickSchedule:
                                      (task.manual ||
                                          task.idleStatus.isEmpty) &&
                                      widget.canQuickScheduleTask(task.name),
                                  quickScheduleLocked: locked,
                                  onSetNextRun: widget.onSetNextRun,
                                  onQuickRun: widget.onQuickRun,
                                  onQuickWait: widget.onQuickWait,
                                  onEditTask: widget.onEditTask,
                                  onDisableTask: _disableTask,
                                  onDismissed: _markTaskHidden,
                                  dragEnabled:
                                      widget.controller.canUseDesktopDragCopy,
                                  swipeEnabled: !_isSwipeDisabled(task),
                                  activeDragPayload:
                                      widget.controller.activeDragPayload.value,
                                ),
                          ],
                      ],
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 7, right: 4),
            child: Glass(
              flat: true,
              radius: 14,
              child: InkWell(
                onTap: widget.addTask,
                child: const SizedBox(
                  height: 34,
                  child: Center(
                    child: Text(
                      '＋ 添加任务',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Builds the local overview search field above the task list.
  Widget _buildSearchField() {
    return TextField(
      controller: _searchController,
      decoration: InputDecoration(
        isDense: true,
        prefixIcon: const Icon(Icons.search_rounded),
        hintText: I18n.taskSearchHint.tr,
        border: const OutlineInputBorder(),
      ),
      onChanged: (value) => setState(() {
        _searchQuery = value.trim().toLowerCase();
      }),
    );
  }

  /// Returns the placeholder message for the current filtered view.
  String get _emptyMessage {
    return _searchQuery.isEmpty ? I18n.homeNoTask.tr : I18n.taskNotFound.tr;
  }

  /// Collects the current overview task snapshot from the active script model.
  List<TaskStatusViewData> _collectTasks(ScriptModel model) {
    final tasks = <TaskStatusViewData>[];
    final runningName = model.runningTask.value.taskName.value.trim();
    final actualRunningName = model.state.value == ScriptState.running
        ? (model.actualRunningTaskName.value ?? runningName)
        : '';
    if (runningName.isNotEmpty) {
      tasks.add(
        TaskStatusViewData(
          rowId: 'running::$runningName',
          name: runningName,
          type:
              model.state.value == ScriptState.running &&
                  actualRunningName == runningName
              ? TaskStatusType.running
              : TaskStatusType.pending,
          manual: model.manualTaskList.any(
            (item) => item['name'] == runningName,
          ),
          idleStatus:
              model.idleTaskList.any((item) => item['name'] == runningName)
              ? (actualRunningName == runningName ? '闲时执行中' : '闲时执行 · 等待执行')
              : model.manualTaskList.any((item) => item['name'] == runningName)
              ? (actualRunningName == runningName ? '手动执行中' : '立即执行 · 等待执行')
              : '',
        ),
      );
    }
    for (final entry in model.pendingTaskList.indexed) {
      final name = entry.$2.taskName.value.trim();
      if (name.isEmpty) {
        continue;
      }
      if (model.idleTaskList.any((item) => item['name'] == name)) continue;
      final timeText = entry.$2.nextRun.value.trim();
      final immediate = model.immediateTaskList.any(
        (item) => item['name'] == name,
      );
      final manual = model.manualTaskList.any((item) => item['name'] == name);
      final suspension = model.suspendedTaskList.firstWhereOrNull(
        (item) => item['name'] == name,
      );
      tasks.add(
        TaskStatusViewData(
          rowId: 'pending::${entry.$1}::$name::$timeText',
          name: name,
          type: TaskStatusType.pending,
          manual: manual || immediate,
          idleStatus: suspension != null
              ? '${suspension['status']} · 已执行 ${suspension['count']} 次'
              : immediate
              ? '立即执行 · ${actualRunningName.isNotEmpty ? '等待奖励结算后优先执行' : '等待执行'}'
              : manual
              ? '手动执行 · 等待执行'
              : '',
          timeText: timeText,
        ),
      );
    }
    for (final entry in model.waitingTaskList.indexed) {
      final name = entry.$2.taskName.value.trim();
      if (name.isEmpty) {
        continue;
      }
      if (model.idleTaskList.any((item) => item['name'] == name)) continue;
      final timeText = entry.$2.nextRun.value.trim();
      tasks.add(
        TaskStatusViewData(
          rowId: 'waiting::${entry.$1}::$name::$timeText',
          name: name,
          type: model.suspendedTaskList.any((t) => t['name'] == name)
              ? TaskStatusType.pending
              : TaskStatusType.waiting,
          idleStatus:
              model.suspendedTaskList
                  .where((t) => t['name'] == name)
                  .map((t) => '${t["status"]} · 已执行 ${t["count"]} 次')
                  .firstOrNull ??
              '',
          timeText: timeText,
        ),
      );
    }
    for (final idle in model.idleTaskList) {
      final name = idle['name']?.toString() ?? '';
      if (name.isEmpty || name == runningName) continue;
      tasks.add(
        TaskStatusViewData(
          rowId: 'idle::$name',
          name: name,
          type: TaskStatusType.waiting,
          idleStatus:
              '闲时执行 · ${idle['status']} · ${idle['goal']} · 已完成 ${idle['count']} 次 · 累计 ${((idle['seconds'] as num? ?? 0) / 60).floor()} 分钟',
        ),
      );
    }
    for (final manual in model.manualTaskList) {
      final name = manual['name']?.toString() ?? '';
      if (model.suspendedTaskList.any((item) => item['name'] == name)) continue;
      if (name.isEmpty || tasks.any((task) => task.name == name)) continue;
      tasks.add(
        TaskStatusViewData(
          rowId: 'manual::$name',
          name: name,
          type: TaskStatusType.waiting,
          idleStatus: '手动执行 · ${manual['status']}',
          manual: true,
        ),
      );
    }
    for (final suspended in model.suspendedTaskList) {
      final name = suspended['name']?.toString() ?? '';
      if (name.isEmpty || tasks.any((task) => task.name == name)) continue;
      tasks.add(
        TaskStatusViewData(
          rowId: 'suspended::$name',
          name: name,
          type: TaskStatusType.waiting,
          idleStatus: '${suspended['status']} · 已执行 ${suspended['count']} 次',
        ),
      );
    }
    return tasks;
  }

  /// Returns whether one overview task matches the local search query.
  bool _matchesTaskQuery(TaskStatusViewData task) {
    if (_searchQuery.isEmpty) {
      return true;
    }
    final localized = task.name.tr.toLowerCase();
    final original = task.name.toLowerCase();
    return localized.contains(_searchQuery) || original.contains(_searchQuery);
  }

  /// Requests disabling one overview task across the current linker scope.
  Future<bool> _disableTask(String taskName) {
    return widget.controller.toggleTaskEnabled(
      scriptName: widget.scriptModel.name,
      taskName: taskName,
      enable: false,
    );
  }

  /// Returns whether the overview row must reject left-swipe interaction.
  bool _isSwipeDisabled(TaskStatusViewData task) {
    return widget.scriptModel.state.value == ScriptState.running &&
        task.type == TaskStatusType.running;
  }

  /// Records one task that already finished its left-slide removal animation.
  void _markTaskHidden(String rowId) {
    setState(() {
      _hiddenTaskIds.add(rowId);
    });
  }

  /// Clears local search and hidden-row state when the active config changes.
  void _clearSearchState() {
    _hiddenTaskIds.clear();
    _searchController.clear();
    _searchQuery = '';
  }

  void _scrollTaskListToTop() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) {
        return;
      }
      _scrollController.jumpTo(0);
    });
  }

  /// Releases optimistic hidden rows once the backend snapshot no longer emits them.
  void _pruneHiddenTaskIds(List<TaskStatusViewData> tasks) {
    final activeIds = tasks.map((task) => task.rowId).toSet();
    final staleIds = _hiddenTaskIds
        .where((rowId) => !activeIds.contains(rowId))
        .toList();
    if (staleIds.isEmpty) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || staleIds.isEmpty) {
        return;
      }
      setState(() {
        _hiddenTaskIds.removeAll(staleIds);
      });
    });
  }
}
