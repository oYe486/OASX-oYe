part of 'config_workbench.dart';

class _Catalog extends StatefulWidget {
  const _Catalog({
    super.key,
    required this.owner,
    required this.script,
    required this.reset,
  });
  final _DesktopState owner;
  final ScriptModel script;
  final int reset;
  @override
  State<_Catalog> createState() => _CatalogState();
}

class _CatalogState extends State<_Catalog> {
  HomeDashboardController get desk => widget.owner.desk;
  ConfigWorkbench get host => widget.owner.host;
  late Future<Map<String, List<String>>> menu;
  String? group;
  String query = '';
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  IconData categoryIcon(String? id) => switch (id) {
    null => Icons.grid_view_rounded,
    'Config' => Icons.tune_rounded,
    I18n.dailyTask || 'Daily' => Icons.light_mode_rounded,
    I18n.weeklyTask => Icons.date_range_rounded,
    I18n.soulZones => Icons.bolt_rounded,
    I18n.activityTask => Icons.celebration_rounded,
    I18n.guild => Icons.groups_rounded,
    I18n.liverEmperorExclusive => Icons.local_fire_department_rounded,
    I18n.tools || I18n.tool => Icons.handyman_rounded,
    _ => Icons.folder_rounded,
  };

  int filter = 0;
  bool list = false, batch = false;
  final selected = <String>{}, busy = <String>{};
  @override
  void initState() {
    super.initState();
    menu = ApiClient().getScriptMenu();
  }

  Future<bool> toggle(String name, bool enable) async {
    if (!mounted ||
        busy.contains(name) ||
        desk.activeScriptName.value != widget.script.name) {
      return false;
    }
    setState(() => busy.add(name));
    try {
      return await desk.quickToggleTaskEnabled(
        scriptName: widget.script.name,
        taskName: name,
        enable: enable,
      );
    } catch (_) {
      return false;
    } finally {
      if (mounted) setState(() => busy.remove(name));
    }
  }

  Future<void> apply(bool value) async {
    final todo = selected.toList();
    for (final name in todo) {
      if (!mounted) return;
      final ok = await toggle(name, value);
      if (mounted && ok) setState(() => selected.remove(name));
    }
    if (!mounted) return;
    if (selected.isEmpty) {
      setState(() => batch = false);
    } else {
      Get.snackbar('部分任务未保存', '已保留未成功的任务，可重试');
    }
  }

  Future<void> quick(String name) async {
    if (!desk.canQuickScheduleTask(widget.script, name) ||
        desk.isBulkQuickScheduling) {
      return;
    }
    final run = await showDialog<bool>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(name.tr),
        children: [
          for (final run in [true, false])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, run),
              child: Glass(
                flat: true,
                radius: 14,
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(
                      run ? Icons.play_arrow_rounded : Icons.more_time_rounded,
                      color: accent(ctx),
                      size: 19,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        run ? I18n.homeQuickRun.tr : I18n.homeQuickWait.tr,
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, size: 16),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (run != null &&
        mounted &&
        widget.script.name == desk.activeScriptName.value) {
      await host._quickSchedule(name, run, 'catalog');
    }
  }

  Widget tile(BuildContext c, String name, bool enabled) {
    final can = supportsTaskScheduling(name);
    final on = batch ? selected.contains(name) : enabled;
    void select() {
      if (busy.isEmpty) {
        setState(() {
          if (!selected.add(name)) selected.remove(name);
        });
      }
    }

    return Glass(
      solid: on,
      flat: !on,
      radius: 20,
      child: InkWell(
        onTap: batch
            ? (can ? select : null)
            : () => host._openTaskFromSource(
                context,
                name,
                HomeTaskParameterEntrySource.tasks,
              ),
        onSecondaryTap: can && !batch ? () => quick(name) : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: on ? ink : muted(c).withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  can ? taskIcon(name.tr) : Icons.tune_rounded,
                  size: 20,
                  color: on ? Colors.white : muted(c),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.tr,
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    if (!list)
                      Text(
                        !can
                            ? '通用配置'
                            : enabled
                            ? '已启用'
                            : '未启用',
                        style: TextStyle(
                          color: enabled ? accent(c) : muted(c),
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              if (busy.contains(name))
                const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else if (can)
                GIcon(
                  on
                      ? Icons.check_circle_rounded
                      : Icons.add_circle_outline_rounded,
                  batch
                      ? '选择'
                      : enabled
                      ? '停用任务'
                      : '启用任务',
                  batch
                      ? select
                      : () async {
                          if (!await toggle(name, !enabled) && mounted) {
                            Get.snackbar('保存失败', name.tr);
                          }
                        },
                  color: on ? accent(c) : muted(c),
                )
              else
                const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext c) => FutureBuilder<Map<String, List<String>>>(
    future: menu,
    builder: (context, snap) {
      if (snap.hasError) {
        return Center(
          child: capsule(
            c,
            '重新加载任务',
            Icons.refresh,
            () => setState(() => menu = ApiClient().getScriptMenu()),
          ),
        );
      }
      if (!snap.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final groups = {
        for (final e in snap.data!.entries)
          e.key: SettingsLayout.catalog(e.key, e.value).toSet(),
      }..removeWhere((_, tasks) => tasks.isEmpty);
      final all = groups.values.expand((g) => g).toSet();
      return Obx(() {
        final enabled = desk.enabledTaskNamesFor(widget.script);
        bool visible(String name) =>
            (filter == 0 ||
                supportsTaskScheduling(name) &&
                    enabled.contains(name) == (filter == 1)) &&
            (query.isEmpty ||
                name.tr.toLowerCase().contains(query) ||
                name.toLowerCase().contains(query) ||
                SettingsLayout.matches(name, query));
        final cats = <String?, Set<String>>{null: all, ...groups};
        return DeskSplit(
          id: 'catalog',
          initial: .22,
          minFirst: 159,
          minSecond: 444,
          maxFirst: 314,
          reset: widget.reset,
          first: Glass(
            radius: 24,
            padding: const EdgeInsets.all(10),
            child: Column(
              children: [
                TextField(
                  controller: search,
                  onChanged: (v) =>
                      setState(() => query = v.trim().toLowerCase()),
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded, size: 18),
                    prefixIconConstraints: const BoxConstraints(minWidth: 32),
                    suffixIconConstraints: const BoxConstraints(minWidth: 28),
                    suffixIcon: query.isEmpty
                        ? null
                        : GIcon(Icons.close_rounded, '清空搜索', () {
                            search.clear();
                            setState(() => query = '');
                          }, size: 28),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 6,
                    ),
                    hintText: '搜索任务',
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    padding: EdgeInsets.zero,
                    children: [
                      for (final e in cats.entries)
                        GlassMenuItem(
                          icon: categoryIcon(e.key),
                          label: e.key?.tr ?? '全部任务',
                          count: e.value.where(visible).length,
                          selected: e.key == group,
                          onTap: () => setState(() => group = e.key),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          second: Column(
            children: [
              Row(
                children: [
                  Expanded(child: titleText('任务管理')),
                  GIcon(
                    list ? Icons.grid_view : Icons.view_list_rounded,
                    list ? '卡片视图' : '列表视图',
                    () => setState(() => list = !list),
                  ),
                  capsule(
                    c,
                    batch ? '结束批量' : '批量管理',
                    Icons.checklist_rounded,
                    busy.isNotEmpty
                        ? null
                        : () => setState(() {
                            batch = !batch;
                            selected.clear();
                          }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  segments(
                    c,
                    ['全部', '已启用', '未启用'],
                    filter,
                    (i) => setState(() => filter = i),
                  ),
                  const Spacer(),
                  if (batch) ...[
                    Text('已选 ${selected.length}'),
                    for (final v in [true, false])
                      TextButton(
                        onPressed: busy.isEmpty && selected.isNotEmpty
                            ? () => apply(v)
                            : null,
                        child: Text(v ? '启用' : '停用'),
                      ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, b) {
                    final cols = list
                        ? 1
                        : (b.maxWidth / 214).floor().clamp(1, 3);
                    final width = (b.maxWidth - 10 - (cols - 1) * 12) / cols;
                    final seen = <String>{};
                    final visibleGroups = {
                      for (final e in groups.entries)
                        if (group == null || group == e.key)
                          e.key: e.value
                              .where((n) => visible(n) && seen.add(n))
                              .toList(),
                    };
                    if (seen.isEmpty) {
                      return const Center(child: Text('没有匹配的任务'));
                    }
                    return ListView(
                      padding: const EdgeInsets.only(bottom: 22),
                      children: [
                        for (final e in visibleGroups.entries)
                          if (e.value.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 10,
                              ),
                              child: Text(
                                e.key.tr,
                                style: TextStyle(
                                  color: muted(c),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Wrap(
                              runSpacing: 11,
                              spacing: 12,
                              children: [
                                for (final name in e.value)
                                  SizedBox(
                                    width: width,
                                    height: list ? 53 : 72,
                                    child: tile(
                                      c,
                                      name,
                                      enabled.contains(name),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                          ],
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      });
    },
  );
}
