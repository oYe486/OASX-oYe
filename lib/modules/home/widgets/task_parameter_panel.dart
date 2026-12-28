import 'package:flutter/material.dart';
import 'glass.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/args/index.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/modules/home/models/config_model.dart';
import 'package:oasx/modules/home/widgets/task_json_transfer_actions.dart';
import 'package:oasx/translation/i18n_content.dart';

class TaskParameterPanel extends StatefulWidget {
  const TaskParameterPanel({
    super.key,
    required this.controller,
    required this.scriptModel,
    required this.onBack,
  });

  final HomeDashboardController controller;
  final ScriptModel scriptModel;
  final Future<void> Function() onBack;

  @override
  State<TaskParameterPanel> createState() => _TaskParameterPanelState();
}

class _TaskParameterPanelState extends State<TaskParameterPanel> {
  Future<void>? _loadFuture;
  String _loadKey = '';
  String _query = '';
  bool _search = false;
  String _loadScopeKey = '';
  String _scriptName = '';
  String _taskName = '';
  int _reloadSerial = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureLoad();
  }

  @override
  void didUpdateWidget(covariant TaskParameterPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureLoad();
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      _ensureLoad();
      final dragPayload = widget.controller.activeDragPayload.value;
      final canDragGroups = widget.controller.canUseDesktopDragCopy;
      if (_taskName.isEmpty) {
        return const SizedBox.shrink();
      }
      final future = _loadFuture;
      if (future == null) {
        return const SizedBox.shrink();
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () async {
                  await widget.onBack();
                },
                icon: const Icon(Icons.arrow_back_rounded),
              ),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: ink,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  taskIcon(_taskName.tr),
                  color: Colors.white,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _taskName.tr,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      _scriptName,
                      style: TextStyle(color: muted(context), fontSize: 11),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: '搜索参数',
                icon: Icon(_search ? Icons.search_off : Icons.search),
                onPressed: () => setState(() {
                  _search = !_search;
                  _query = '';
                }),
              ),
              if (SettingsLayout.pages.containsKey(_taskName))
                IconButton(
                  tooltip: 'settings_transfer'.tr,
                  icon: const Icon(Icons.import_export_rounded),
                  onPressed: () => _showSettingsTransfer(context),
                )
              else
                TaskJsonTransferActions(
                  configName: _scriptName,
                  taskName: _taskName,
                  onImported: _reloadCurrentTask,
                ),
            ],
          ),
          if (_search)
            TextField(
              key: ValueKey(_loadKey),
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '搜索参数名称或说明',
                prefixIcon: Icon(Icons.search_rounded, size: 18),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          const SizedBox(height: 8),
          Expanded(
            child: FutureBuilder<void>(
              key: ValueKey(_loadKey),
              future: future,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Text('${I18n.error.tr}: ${snapshot.error}'),
                  );
                }
                return Args(
                  key: ValueKey<String>('args-$_loadKey'),
                  scriptName: _scriptName,
                  taskName: _taskName,
                  query: _query,
                  groupDraggable: canDragGroups,
                  stagingMode: true,
                  activeDragPayload: dragPayload,
                  groupDragPayloadBuilder: canDragGroups
                      ? (groupName) => widget.controller.buildGroupDragPayload(
                          sourceConfig: _scriptName,
                          taskName: _taskName,
                          groupName: groupName,
                        )
                      : null,
                  onGroupDragStarted: widget.controller.startConfigDrag,
                  onGroupDragEnded: widget.controller.clearConfigDrag,
                  onCancel: () async {
                    await widget.controller.closeTaskParameters();
                  },
                );
              },
            ),
          ),
        ],
      );
    });
  }

  // The import endpoint replaces one complete stored task. Make that
  // scope explicit instead of silently overwriting fields on other pages.
  Future<void> _showSettingsTransfer(BuildContext context) {
    const labels = {
      I18n.script: 'settings_transfer_script',
      I18n.restart: 'settings_transfer_restart',
      I18n.globalGame: 'settings_transfer_global',
    };
    final config = _scriptName;
    final tasks = SettingsLayout.sources(_taskName);
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('settings_transfer'.tr),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('settings_transfer_scope'.tr),
              for (final task in tasks) ...[
                const Divider(),
                Text(labels[task]!.tr),
                TaskJsonTransferActions(
                  configName: config,
                  taskName: task,
                  onImported: () async {
                    if (dialogContext.mounted) Navigator.pop(dialogContext);
                    if (mounted && _scriptName == config) {
                      await _reloadCurrentTask();
                    }
                  },
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(
              MaterialLocalizations.of(dialogContext).closeButtonLabel,
            ),
          ),
        ],
      ),
    );
  }

  void _ensureLoad() {
    final nextTask = widget.controller.activeTaskName.value.trim();
    final nextScript = widget.scriptModel.name.trim();
    final nextScope = widget.controller.linkedScopeScriptsFor(nextScript);
    final argsController = Get.find<ArgsController>();
    final nextScopeKey = '$nextScript/$nextTask';
    if (nextTask.isEmpty || nextScopeKey == _loadScopeKey) {
      if (nextTask.isEmpty) {
        _loadKey = '';
        _loadScopeKey = '';
        _loadFuture = null;
        _scriptName = '';
        _taskName = '';
        argsController.updateScopeScripts(const []);
      } else {
        argsController.updateScopeScripts(nextScope, config: nextScript);
      }
      return;
    }
    _startLoad(nextScript, nextTask, nextScope);
  }

  Future<void> _reloadCurrentTask() async {
    final script = _scriptName.trim();
    final task = _taskName.trim();
    if (script.isEmpty || task.isEmpty) {
      return;
    }
    _reloadSerial++;
    final scope = widget.controller.linkedScopeScriptsFor(script);
    setState(() {
      _startLoad(script, task, scope, force: true);
    });
    await _loadFuture;
  }

  void _startLoad(
    String script,
    String task,
    List<String> scope, {
    bool force = false,
  }) {
    _scriptName = script;
    if (_taskName != task) {
      _query = '';
      _search = false;
    }
    _taskName = task;
    _loadScopeKey = '$script/$task';
    if (force) {
      _loadKey = '$_loadScopeKey/$_reloadSerial';
    } else {
      _loadKey = _loadScopeKey;
    }
    final argsController = Get.find<ArgsController>();
    _loadFuture = argsController.loadGroups(
      config: _scriptName,
      task: _taskName,
      stagingMode: true,
      scopeScripts: scope,
      scheduleTargets: widget.controller.resolveLinkedTaskTargets,
      saveArgumentOverride: (config, task, group, argument, type, value) {
        return widget.controller.applyLinkedSetArgument(
          config: config,
          task: task,
          group: group,
          argument: argument,
          type: type,
          value: value,
        );
      },
    );
  }
}
