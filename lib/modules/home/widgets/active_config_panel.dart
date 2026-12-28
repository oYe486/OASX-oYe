import 'package:flutter/material.dart';
import 'glass.dart';
import 'package:get/get.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/home/models/home_workbench_layout.dart';
import 'package:oasx/modules/home/widgets/config_state_indicator.dart';
import 'package:oasx/modules/home/widgets/log_monitor_panel.dart';
import 'package:oasx/modules/home/widgets/statistics_panel.dart';
import 'package:oasx/modules/home/widgets/task_catalog_panel.dart';
import 'package:oasx/modules/home/widgets/task_status_panel.dart';
import 'package:oasx/translation/i18n_content.dart';

class ActiveConfigPanel extends StatelessWidget {
  const ActiveConfigPanel({
    super.key,
    required this.controller,
    required this.layoutMode,
    required this.onChangeTab,
    required this.onOpenTask,
    required this.onTogglePower,
    required this.onRenameScript,
    required this.onDeleteScript,
    required this.onSetNextRun,
    required this.onQuickRun,
    required this.onQuickWait,
    required this.onBulkQuickRun,
    required this.onBulkQuickWait,
    this.onExpandRightSidebar,
    this.onBackToScripts,
  });

  final HomeDashboardController controller;
  final HomeWorkbenchLayoutMode layoutMode;
  final Future<void> Function(HomeWorkbenchTab tab) onChangeTab;
  final Future<void> Function(
    String taskName,
    HomeTaskParameterEntrySource source,
  )
  onOpenTask;
  final Future<void> Function(String scriptName, bool enable) onTogglePower;
  final Future<void> Function(String scriptName) onRenameScript;
  final Future<void> Function(String scriptName) onDeleteScript;
  final Future<void> Function(String taskName, String nextRun) onSetNextRun;
  final Future<void> Function(String taskName, String source) onQuickRun;
  final Future<void> Function(String taskName, String source) onQuickWait;
  final Future<void> Function() onBulkQuickRun;
  final Future<void> Function() onBulkQuickWait;
  final VoidCallback? onExpandRightSidebar;
  final VoidCallback? onBackToScripts;

  @override
  Widget build(BuildContext context) {
    return Glass(
      flat: true,
      solid: true,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Obx(() {
          final script = controller.activeScriptModel;
          final currentTab = controller.displayedWorkbenchTabFor(layoutMode);
          final tabs = controller.workbenchTabsFor(layoutMode);
          if (script == null) {
            return Center(child: Text(I18n.homeNoScriptSelected.tr));
          }
          final isRunning = script.state.value == ScriptState.running;
          final bulkMode = controller.bulkQuickScheduleMode.value;
          final hasBulkTasks = controller
              .quickSchedulableTaskNamesFor(script)
              .isNotEmpty;
          final isBulkIdle = bulkMode == HomeBulkQuickScheduleMode.none;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (onBackToScripts != null)
                    IconButton(
                      tooltip: I18n.scriptList.tr,
                      onPressed: onBackToScripts,
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                  Expanded(
                    child: Text(
                      script.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  IdleCloseSwitch(
                    key: ValueKey(script.name),
                    script: script.name,
                  ),
                  _BulkQuickScheduleButton(
                    icon: Icons.flash_on_rounded,
                    tooltip: I18n.homeQuickRunAll.tr,
                    loading: bulkMode == HomeBulkQuickScheduleMode.runNow,
                    onPressed: isBulkIdle && hasBulkTasks
                        ? onBulkQuickRun
                        : null,
                  ),
                  _BulkQuickScheduleButton(
                    icon: Icons.schedule_rounded,
                    tooltip: I18n.homeQuickWaitAll.tr,
                    loading: bulkMode == HomeBulkQuickScheduleMode.waitNow,
                    onPressed: isBulkIdle && hasBulkTasks
                        ? onBulkQuickWait
                        : null,
                  ),
                  const SizedBox(width: 8),
                  ConfigStateIndicator(
                    state: controller.scriptStateFor(script),
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: isRunning ? I18n.stop.tr : I18n.run.tr,
                    onPressed: () => onTogglePower(script.name, !isRunning),
                    icon: const Icon(Icons.power_settings_new_rounded),
                  ),
                  if (onExpandRightSidebar != null) const SizedBox(width: 8),
                  if (onExpandRightSidebar != null)
                    IconButton.filledTonal(
                      key: const ValueKey<String>(
                        'home-workbench-expand-right-sidebar',
                      ),
                      tooltip: I18n.homeRestoreSidebar.tr,
                      onPressed: onExpandRightSidebar,
                      icon: const Icon(
                        Icons.keyboard_double_arrow_left_rounded,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: tabs
                    .map(
                      (tab) => ChoiceChip(
                        label: Text(_tabLabel(tab)),
                        showCheckmark: false,
                        selected: currentTab == tab,
                        onSelected: (_) => onChangeTab(tab),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: layoutMode == HomeWorkbenchLayoutMode.threePane
                    ? _buildTabContent(script, currentTab)
                    : RetainedLogContent(
                        showLog: currentTab == HomeWorkbenchTab.logs,
                        log: LogMonitorPanel(scriptName: script.name),
                        content: currentTab == HomeWorkbenchTab.logs
                            ? const SizedBox.shrink()
                            : _buildTabContent(script, currentTab),
                      ),
              ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildTabContent(ScriptModel script, HomeWorkbenchTab currentTab) {
    return switch (currentTab) {
      HomeWorkbenchTab.status => TaskStatusPanel(
        controller: controller,
        scriptModel: script,
        canQuickScheduleTask: (taskName) =>
            controller.canQuickScheduleTask(script, taskName),
        onSetNextRun: onSetNextRun,
        onQuickRun: (name) => onQuickRun(name, 'overview'),
        onQuickWait: (name) => onQuickWait(name, 'overview'),
        onEditTask: (taskName) =>
            onOpenTask(taskName, HomeTaskParameterEntrySource.overview),
      ),
      HomeWorkbenchTab.tasks => TaskCatalogPanel(
        controller: controller,
        scriptModel: script,
        onOpenTask: (taskName) =>
            onOpenTask(taskName, HomeTaskParameterEntrySource.tasks),
        onQuickRun: (name) => onQuickRun(name, 'catalog'),
        onQuickWait: (name) => onQuickWait(name, 'catalog'),
      ),
      HomeWorkbenchTab.stats => const ScriptStatisticsPanel(),
      HomeWorkbenchTab.logs => LogMonitorPanel(scriptName: script.name),
    };
  }

  String _tabLabel(HomeWorkbenchTab value) {
    return switch (value) {
      HomeWorkbenchTab.status => I18n.overview.tr,
      HomeWorkbenchTab.tasks => I18n.homeTasksTab.tr,
      HomeWorkbenchTab.stats => I18n.homeStatsTab.tr,
      HomeWorkbenchTab.logs => I18n.log.tr,
    };
  }
}

class _BulkQuickScheduleButton extends StatelessWidget {
  const _BulkQuickScheduleButton({
    required this.icon,
    required this.tooltip,
    required this.loading,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final bool loading;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: loading ? null : onPressed,
      icon: loading
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Theme.of(context).colorScheme.primary,
              ),
            )
          : Icon(icon),
    );
  }
}

class IdleCloseSwitch extends StatefulWidget {
  const IdleCloseSwitch({required super.key, required this.script});

  final String script;

  @override
  State<IdleCloseSwitch> createState() => IdleCloseSwitchState();
}

class IdleCloseSwitchState extends State<IdleCloseSwitch> {
  static const group = 'optimization';
  static const field = 'idle_close_emulator_enable';
  bool? enabled;
  bool busy = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    bool? value;
    try {
      final args = await ApiClient().getScriptTask(widget.script, I18n.script);
      if (args[group] case final List items) {
        for (final item in items) {
          if (item case {'name': field, 'value': final bool current}) {
            value = current;
            break;
          }
        }
      }
    } catch (_) {
      // Keep the retry action available when the server is unreachable.
    }
    if (!mounted) return;
    setState(() {
      enabled = value;
      busy = false;
    });
  }

  Future<void> _save(bool value) async {
    if (busy) return;
    setState(() => busy = true);
    bool saved;
    try {
      saved = await ApiClient().putScriptArg(
        widget.script,
        I18n.script,
        group,
        field,
        'boolean',
        value,
      );
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() {
      if (saved) enabled = value;
      busy = false;
    });
    if (!saved) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(I18n.homeIdleCloseFailed.tr)));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (enabled == null && !busy) {
      return IconButton(
        tooltip: '${I18n.homeIdleClose.tr} · ${I18n.retry.tr}',
        icon: const Icon(Icons.refresh_rounded),
        onPressed: () {
          setState(() => busy = true);
          _load();
        },
      );
    }
    return Tooltip(
      message: I18n.homeIdleClose.tr,
      child: Switch(
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        value: enabled ?? false,
        onChanged: busy ? null : _save,
      ),
    );
  }
}
