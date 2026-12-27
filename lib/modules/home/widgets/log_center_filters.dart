part of 'log_center_panel.dart';

Future<void> _editLogFilter(
  BuildContext context,
  ScriptLogBrowserController controller,
) async {
  final filter = controller.filter.value;
  final tasks = controller.projection.tasks.toList()..sort();
  if (filter.task.isNotEmpty &&
      filter.task != LogFilter.current &&
      !tasks.contains(filter.task)) {
    tasks.add(filter.task);
  }
  var mode = controller.mode.value;
  var topic = filter.topic;
  var task = filter.task;
  var fold = filter.fold;
  var hide = filter.hideActions;
  var query = filter.query;
  var start = filter.start;
  var end = filter.end;
  final form = GlobalKey<FormState>();
  String? validateTime(String? value) {
    final text = value?.trim() ?? '';
    if (text.isEmpty || RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(text)) {
      return null;
    }
    return '请输入 HH:mm';
  }

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, update) {
        void apply() {
          if (form.currentState?.validate() != true) return;
          controller.applyFilter(
            LogFilter(
              topic: topic,
              query: query.trim(),
              task: task,
              start: start.trim(),
              end: end.trim(),
              fold: fold,
              hideActions: hide,
            ),
            mode,
          );
          Navigator.pop(ctx);
        }

        return AlertDialog(
          title: const Text('筛选与显示'),
          scrollable: true,
          content: SizedBox(
            width: 405,
            child: Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final item in LogMode.values)
                        ChoiceChip(
                          label: Text(item.label),
                          selected: item == mode,
                          showCheckmark: false,
                          onSelected: (_) => update(() => mode = item),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(switch (mode) {
                    LogMode.compact => '保留任务进度、结果和异常，搜索时也会显示匹配的细节。',
                    LogMode.standard => '显示已加载的日志，简化时间和坐标。',
                    LogMode.diagnostic => '显示已记录的详细时间、源文件和操作坐标。旧后端可能只有简短文本。',
                  }, style: Theme.of(ctx).textTheme.bodySmall),
                  const SizedBox(height: 16),
                  TextFormField(
                    initialValue: query,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: '搜索已加载的日志',
                      prefixIcon: Icon(Icons.search),
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) => query = v,
                    onFieldSubmitted: (_) => apply(),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 2,
                    children: [
                      for (final item in LogTopic.values)
                        ChoiceChip(
                          label: Text(item.label),
                          selected: item == topic,
                          showCheckmark: false,
                          onSelected: (_) => update(() => topic = item),
                        ),
                    ],
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: task,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: '任务范围'),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('全部任务')),
                      const DropdownMenuItem(
                        value: LogFilter.current,
                        child: Text('仅当前执行任务'),
                      ),
                      for (final name in tasks)
                        DropdownMenuItem(
                          value: name,
                          child: Text(name.tr, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => update(() => task = v ?? ''),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          initialValue: start,
                          validator: validateTime,
                          onChanged: (v) => start = v,
                          decoration: const InputDecoration(
                            labelText: '开始时间',
                            hintText: '08:00',
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: TextFormField(
                          initialValue: end,
                          validator: validateTime,
                          onChanged: (v) => end = v,
                          decoration: const InputDecoration(
                            labelText: '结束时间',
                            hintText: '18:00',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '按每天的时分筛选，支持跨午夜。留空表示不限。',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: fold && mode != LogMode.diagnostic,
                    title: const Text('折叠连续重复的等待提示'),
                    onChanged: mode == LogMode.diagnostic
                        ? null
                        : (v) => update(() => fold = v),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: hide,
                    title: const Text('隐藏底层点击、滑动和耗时'),
                    onChanged: (v) => update(() => hide = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                controller.applyFilter(const LogFilter(), LogMode.standard);
                Navigator.pop(ctx);
              },
              child: const Text('恢复默认'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(onPressed: apply, child: const Text('应用')),
          ],
        );
      },
    ),
  );
}

class _LogSummary extends StatelessWidget {
  const _LogSummary(
    this.controller,
    this.projection, {
    required this.following,
    required this.loadOlder,
  });
  final bool following;
  final VoidCallback? loadOlder;
  static final _progress = RegExp(r'第 (\d+/\d+) 场.*?已运行 ([^/]+)');
  final ScriptLogBrowserController controller;
  final LogProjection projection;

  @override
  Widget build(BuildContext context) {
    final filter = controller.filter.value;
    final live = controller.liveTask;
    final state = <String>[controller.mode.value.label];
    if (live.isNotEmpty) state.add('执行中 · ${live.tr}');
    if (live.isNotEmpty && following) {
      for (final line in controller.lines.reversed) {
        if (line.task != live) break;
        if (line.text.contains('[调度] 开始执行') ||
            line.text.contains('[调度] 结束执行') ||
            line.text.contains('[手动] 开始执行')) {
          break;
        }
        final match = _progress.firstMatch(line.text);
        if (match != null) {
          state.add('${match[1]} 场 · 已运行 ${match[2]}');
          break;
        }
      }
    }
    if (filter.active) {
      state.add('${projection.copyLines.length}/${controller.lines.length} 条');
      if (filter.topic != LogTopic.all) state.add(filter.topic.label);
      if (filter.query.isNotEmpty) state.add('“${filter.query}”');
      if (filter.task.isNotEmpty) {
        state.add(filter.task == LogFilter.current ? '当前任务' : filter.task.tr);
      }
      if (filter.start.isNotEmpty || filter.end.isNotEmpty) {
        state.add('${filter.start}–${filter.end}');
      }
    }
    final label = state.join('   ·   ');
    return Row(
      children: [
        Expanded(
          child: Tooltip(
            message: label,
            child: InkWell(
              onTap: () => _editLogFilter(context, controller),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                  style: Theme.of(context).textTheme.labelMedium,
                ),
              ),
            ),
          ),
        ),
        if (loadOlder != null)
          IconButton(
            tooltip: '查看更早的日志',
            constraints: const BoxConstraints.tightFor(width: 30, height: 28),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.history, size: 17),
            onPressed: loadOlder,
          ),
        if (filter.active)
          IconButton(
            tooltip: '清除筛选',
            constraints: const BoxConstraints.tightFor(width: 30, height: 28),
            padding: EdgeInsets.zero,
            icon: const Icon(Icons.close, size: 16),
            onPressed: () => controller.applyFilter(
              const LogFilter(),
              controller.mode.value,
            ),
          ),
      ],
    );
  }
}
