part of 'config_workbench.dart';

class _Overview extends StatefulWidget {
  const _Overview({
    super.key,
    required this.owner,
    required this.script,
    required this.mode,
    required this.side,
    required this.reset,
  });
  final _DesktopState owner;
  final ScriptModel script;
  final int mode, reset;
  final bool side;
  @override
  State<_Overview> createState() => _OverviewState();
}

class _OverviewState extends State<_Overview> {
  _DesktopState get owner => widget.owner;
  ConfigWorkbench get host => owner.host;
  HomeDashboardController get desk => owner.desk;
  ScriptModel get model => widget.script;
  final videoKey = GlobalKey(), logKey = GlobalKey();
  final captures = <(LiveClick, Uint8List, double)>[];
  final settings = Get.find<SettingsController>();
  final prefs = GetStorage();
  late bool range, dots, trail, coords, showMatch;
  bool paused = false;
  bool powerBusy = false;
  LiveClick? latest;
  Timer? age;
  @override
  void initState() {
    super.initState();
    range = prefs.read('v32.range') != false;
    dots = prefs.read('v32.dots') != false;
    trail = prefs.read('v32.trail') == true;
    showMatch = prefs.read('v32.match') == true;
    coords = prefs.read('v32.coords') != false;
  }

  @override
  void dispose() {
    age?.cancel();
    captures.clear();
    super.dispose();
  }

  void capture(LiveClick e, Uint8List image, double aspect) {
    captures.add((e, image, aspect));
    while (captures.length > 20 ||
        captures.fold<int>(0, (n, item) => n + item.$2.length) >
            8 * 1024 * 1024) {
      captures.removeAt(0);
    }
    setState(() => latest = e);
    age?.cancel();
    age = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => latest = null);
    });
  }

  static final action = RegExp(
    r'(\d\d:\d\d:\d\d).*Click\s*\(\s*(\d+),\s*(\d+)\s*\)\s*@\s*(.*)',
  );
  VoidCallback? lookup(String text) {
    if (!text.contains('Click')) return null;
    final match = action.firstMatch(text);
    if (match == null) return null;
    for (final item in captures.reversed) {
      final (e, frame, aspect) = item;
      final clock = DateTime.fromMillisecondsSinceEpoch(
        e.time,
      ).toString().substring(11, 19);
      if (match[1] != clock ||
          int.tryParse(match[2]!) != e.point.dx ||
          int.tryParse(match[3]!) != e.point.dy ||
          !match[4]!.startsWith(e.label)) {
        continue;
      }
      return () => showDialog<void>(
        context: context,
        builder: (c) => Dialog(
          child: SizedBox(
            width: 940,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text('点击回看  ·  $clock  ·  ${e.label}'),
                  subtitle: const Text('点击事件到达时最近一帧'),
                  trailing: GIcon(Icons.close, '关闭', () => Navigator.pop(c)),
                ),
                Flexible(
                  child: AnnotatedVideo(
                    bytes: frame,
                    aspect: aspect,
                    events: [e],
                    range: range,
                    dots: dots,
                    coords: coords,
                    showMatch: showMatch,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return null;
  }

  String get active => model.state.value == ScriptState.running
      ? (model.actualRunningTaskName.value ??
                model.runningTask.value.taskName.value)
            .trim()
      : '';
  String get status => switch (model.state.value) {
    ScriptState.running => active.isEmpty ? '等待任务' : active.tr,
    ScriptState.warning => '配置异常',
    ScriptState.updating => '状态同步中',
    ScriptState.inactive => '配置未启动',
  };
  (String, String)? get next {
    final waiting =
        model.waitingTaskList.where((t) => t.nextRun.value.isNotEmpty).toList()
          ..sort((a, b) => a.nextRun.value.compareTo(b.nextRun.value));
    final t = waiting.firstOrNull;
    return t == null ? null : (t.taskName.value.tr, t.nextRun.value);
  }

  Future<void> power() async {
    if (powerBusy) return;
    setState(() => powerBusy = true);
    try {
      await desk.applySelectionPowerToggle(
        sourceScript: model.name,
        enable: model.state.value != ScriptState.running,
      );
    } catch (_) {
      Get.snackbar('操作失败', '请检查后端连接和配置状态');
    } finally {
      if (mounted) setState(() => powerBusy = false);
    }
  }

  Future<void> edit(String name) => host._openTaskFromSource(
    context,
    name,
    HomeTaskParameterEntrySource.overview,
  );
  Widget tasks({BuildContext? queue}) => TaskStatusPanel(
    controller: desk,
    scriptModel: model,
    canQuickScheduleTask: (task) => desk.canQuickScheduleTask(model, task),
    onSetNextRun: host._setTaskNextRun,
    onQuickRun: (name) => host._quickSchedule(name, true, 'overview'),
    onQuickWait: (name) => host._quickSchedule(name, false, 'overview'),
    onEditTask: (name) {
      if (queue != null) Navigator.pop(queue);
      return edit(name);
    },
    bulkRun: () => host._bulkQuickSchedule(true),
    bulkWait: () => host._bulkQuickSchedule(false),
    addTask: () {
      if (queue != null) Navigator.pop(queue);
      owner.navigate(1);
    },
  );
  void queue() => showDialog<void>(
    context: context,
    builder: (c) => Dialog(
      child: SizedBox(
        width: 530,
        child: Column(
          children: [
            ListTile(
              title: const Text('任务队列'),
              trailing: GIcon(Icons.close, '关闭', () => Navigator.pop(c)),
            ),
            Expanded(child: tasks(queue: c)),
          ],
        ),
      ),
    ),
  );
  Widget header(BuildContext c) {
    final running = model.state.value == ScriptState.running;
    final due = next;
    return LayoutBuilder(
      builder: (context, b) {
        final narrow = b.maxWidth < 554;
        if (narrow) {
          return SizedBox(
            height: 78,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: titleText('运行总览'),
                      ),
                    ),
                    Tooltip(
                      message: '任务队列',
                      child: capsule(
                        c,
                        b.maxWidth < 350 ? '' : '任务队列',
                        Icons.playlist_play_rounded,
                        queue,
                        height: 32,
                      ),
                    ),
                    const SizedBox(width: 6),
                    capsule(
                      c,
                      running ? '停止配置' : '启动配置',
                      running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                      powerBusy || model.state.value == ScriptState.updating
                          ? null
                          : power,
                      primary: true,
                      height: 32,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Expanded(
                      child: due == null
                          ? Text(
                              '已启用 ${desk.enabledTaskNamesFor(model).length} 项任务',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: muted(c)),
                            )
                          : _DueLabel(due),
                    ),
                    Glass(
                      radius: 20,
                      flat: true,
                      padding: const EdgeInsets.only(left: 8),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '空闲时关闭模拟器',
                            style: TextStyle(fontSize: 11, color: muted(c)),
                          ),
                          SizedBox(
                            width: 44,
                            height: 27,
                            child: Transform.scale(
                              scale: .68,
                              child: OverflowBox(
                                maxHeight: 42,
                                maxWidth: 60,
                                child: IdleCloseSwitch(
                                  key: ValueKey(model.name),
                                  script: model.name,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }
        return SizedBox(
          height: 77,
          child: Row(
            children: [
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Flexible(child: titleText('运行总览')),
                        const SizedBox(width: 12),
                        Glass(
                          radius: 25,
                          flat: true,
                          padding: const EdgeInsets.only(left: 10, right: 2),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (b.maxWidth > 488)
                                Text(
                                  '空闲时关闭模拟器',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: muted(c),
                                  ),
                                ),
                              SizedBox(
                                height: 30,
                                width: 47,
                                child: Transform.scale(
                                  scale: .72,
                                  child: OverflowBox(
                                    maxWidth: 60,
                                    maxHeight: 42,
                                    child: IdleCloseSwitch(
                                      key: ValueKey(model.name),
                                      script: model.name,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    if (due == null)
                      Text(
                        '已启用 ${desk.enabledTaskNamesFor(model).length} 项任务',
                        style: TextStyle(color: muted(c), fontSize: 12),
                      )
                    else
                      _DueLabel(due),
                  ],
                ),
              ),
              Tooltip(
                message: '任务队列',
                child: capsule(
                  c,
                  narrow ? '' : '任务队列',
                  Icons.playlist_play_rounded,
                  queue,
                ),
              ),
              const SizedBox(width: 9),
              capsule(
                c,
                powerBusy
                    ? '处理中'
                    : running
                    ? '停止配置'
                    : '启动配置',
                running ? Icons.stop_rounded : Icons.play_arrow_rounded,
                powerBusy || model.state.value == ScriptState.updating
                    ? null
                    : power,
                primary: true,
                height: 41,
              ),
            ],
          ),
        );
      },
    );
  }

  void change(String id, bool value) {
    prefs.write('v32.$id', value);
    setState(() {
      switch (id) {
        case 'range':
          range = value;
        case 'dots':
          dots = value;
        case 'match':
          showMatch = value;
        case 'coords':
          coords = value;
        case 'trail':
          trail = value;
      }
    });
  }

  void options() => showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (c, update) => AlertDialog(
        title: const Text('画面标记'),
        content: SizedBox(
          width: 330,
          child: SingleChildScrollView(
            child: Column(
              children: [
                for (final (id, name, value) in [
                  ('range', '脚本点击范围', range),
                  ('dots', '实际点击位置', dots),
                  ('match', '图像识别区域', showMatch),
                  ('trail', '显示最近三次落点', trail),
                  ('coords', '坐标提示', coords),
                ])
                  SwitchListTile(
                    title: Text(name),
                    value: value,
                    onChanged: (v) => update(() => change(id, v)),
                  ),
                Obx(
                  () => SwitchListTile(
                    title: const Text('模拟器实时画面'),
                    value: settings.enableEmulatorMonitor.value,
                    onChanged: settings.updateEmulatorMonitor,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('完成'),
          ),
        ],
      ),
    ),
  );
  Widget mark(bool isRange, bool compact) {
    final enabled = isRange ? range : dots;
    final label = isRange ? '脚本点击范围' : '实际点击位置';
    return Tooltip(
      message: label,
      child: InkWell(
        onTap: () => change(isRange ? 'range' : 'dots', !enabled),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isRange ? Icons.crop_free : Icons.adjust_rounded,
              color: isRange ? const Color(0xff008fad) : Colors.redAccent,
              size: 16,
            ),
            if (!compact) ...[
              const SizedBox(width: 4),
              Text(label, style: const TextStyle(fontSize: 12)),
            ],
            const SizedBox(width: 6),
            Semantics(
              toggled: enabled,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 30,
                height: 17,
                padding: const EdgeInsets.all(2),
                alignment: enabled
                    ? Alignment.centerRight
                    : Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: enabled
                      ? Appearance.of(context).seed
                      : Colors.blueGrey.shade300,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: const DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                  ),
                  child: SizedBox.square(dimension: 13),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget camera(BuildContext c) {
    final running = model.state.value == ScriptState.running;
    final enabled = settings.enableEmulatorMonitor.value;
    final idle = model.idleTaskList.firstWhereOrNull(
      (e) => e['name'] == active,
    );
    if (!running || !enabled) {
      captures.clear();
      paused = false;
      latest = null;
    }
    return Glass(
      key: videoKey,
      padding: const EdgeInsets.symmetric(horizontal: 13),
      child: Column(
        children: [
          SizedBox(
            height: 39,
            child: Row(
              children: [
                dot(active.isNotEmpty),
                const SizedBox(width: 8),
                Expanded(
                  child: InkWell(
                    onTap: active.isEmpty ? null : () => edit(active),
                    child: Text(
                      status,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                if (idle != null && idle['count'] != null)
                  Text(
                    '已完成 ${idle["count"]} 次   ',
                    style: TextStyle(fontSize: 12, color: muted(c)),
                  ),
                Text(
                  paused ? '画面已暂停' : '模拟器画面',
                  style: TextStyle(color: muted(c), fontSize: 12),
                ),
              ],
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: SizedBox.expand(
                child: !enabled || !running
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: night(c)
                                ? const [Color(0xff152440), Color(0xff222940)]
                                : const [
                                    Color(0xffc3d8f8),
                                    Color(0xffe4e8f8),
                                    Color(0xfff4ece5),
                                  ],
                          ),
                        ),
                        child: Center(
                          child: LayoutBuilder(
                            builder: (c, b) => Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (b.maxHeight > 123)
                                  Icon(
                                    Icons.desktop_windows_outlined,
                                    size: 36,
                                    color: muted(c),
                                  ),
                                if (b.maxHeight > 123)
                                  const SizedBox(height: 12),
                                if (!enabled)
                                  capsule(
                                    c,
                                    '开启模拟器画面',
                                    Icons.videocam_outlined,
                                    () => settings.updateEmulatorMonitor(true),
                                  )
                                else
                                  Text(
                                    '配置运行时显示实时画面',
                                    style: TextStyle(color: muted(c)),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : EmulatorMonitorFrame(
                        key: ValueKey('${model.name}:${ApiClient().address}'),
                        name: model.name,
                        range: range,
                        dots: dots,
                        trail: trail,
                        coords: coords,
                        showMatch: showMatch,
                        paused: paused,
                        onCapture: capture,
                      ),
              ),
            ),
          ),
          SizedBox(
            height: 40,
            child: LayoutBuilder(
              builder: (c, b) => Row(
                children: [
                  mark(true, b.maxWidth < 365),
                  const SizedBox(width: 12),
                  mark(false, b.maxWidth < 365),
                  const Spacer(),
                  GIcon(Icons.tune_rounded, '画面标记', options),
                  GIcon(
                    paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
                    paused ? '继续画面' : '暂停画面',
                    enabled && running
                        ? () => setState(() => paused = !paused)
                        : null,
                  ),
                  GIcon(
                    widget.mode == 2 ? Icons.fullscreen_exit : Icons.fullscreen,
                    widget.mode == 2 ? '返回总览' : '放大画面',
                    () => owner.navigate(widget.mode == 2 ? 0 : 2),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget details(BuildContext c) {
    final e = latest;
    return Glass(
      padding: const EdgeInsets.all(14),
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '运行详情',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              TextButton(
                onPressed: () => owner.navigate(4),
                child: const Text('查看统计'),
              ),
            ],
          ),
          for (final (l, r) in [
            ('当前配置', model.name),
            ('任务状态', status),
            ('下次定时', next == null ? '暂无' : '${next!.$1}  ${next!.$2}'),
            (
              '点击范围',
              e == null || e.bounds.isEmpty
                  ? '—'
                  : e.bounds
                        .map((p) => '${p.dx.round()},${p.dy.round()}')
                        .join(' · '),
            ),
            ('实际位置', e?.caption ?? '—'),
          ])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Text(l, style: TextStyle(color: muted(c))),
                  const SizedBox(width: 10),
                  Expanded(child: Text(r, textAlign: TextAlign.right)),
                ],
              ),
            ),
          Wrap(
            children: [
              TextButton(onPressed: owner.manage, child: const Text('配置管理')),
              TextButton(
                onPressed: () => owner.navigate(5),
                child: const Text('错误诊断'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) => Obx(() {
    final fullVideo = widget.mode == 2;
    final fullLogs = widget.mode == 3;
    final video = camera(c);
    final log = Glass(
      key: logKey,
      child: LogCenterPanel(
        scriptName: model.name,
        compact: !fullLogs,
        expand: () => owner.navigate(3),
        lookup: lookup,
      ),
    );
    if (fullVideo || fullLogs) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Offstage(offstage: fullLogs, child: video),
          Offstage(offstage: fullVideo, child: owner._wideContent(log, 460)),
        ],
      );
    }
    return LayoutBuilder(
      builder: (c, outer) {
        if (outer.maxWidth < 608) {
          return Column(
            children: [
              header(c),
              Expanded(
                child: DeskSplit(
                  id: 'compactList',
                  axis: Axis.vertical,
                  initial: .36,
                  minFirst: 176,
                  minSecond: 285,
                  reset: widget.reset,
                  first: tasks(),
                  second: DeskSplit(
                    id: 'compactVideo',
                    axis: Axis.vertical,
                    initial: .61,
                    minFirst: 155,
                    minSecond: 112,
                    reset: widget.reset,
                    first: video,
                    second: log,
                  ),
                ),
              ),
            ],
          );
        }
        final side = widget.side && outer.maxWidth >= 826;
        return DeskSplit(
          id: 'list${widget.side ? 1 : 0}',
          reset: widget.reset,
          initial: widget.side ? 0.23 : .25,
          minFirst: 224,
          maxFirst: 510,
          minSecond: side ? 580 : 402,
          first: tasks(),
          second: Column(
            children: [
              header(c),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, b) {
                    if (side) {
                      return DeskSplit(
                        id: 'side',
                        reset: widget.reset,
                        initial: .60,
                        minFirst: 290,
                        minSecond: 270,
                        first: DeskSplit(
                          id: 'details',
                          reset: widget.reset,
                          axis: Axis.vertical,
                          initial: .64,
                          minFirst: 170,
                          minSecond: 128,
                          first: video,
                          second: details(c),
                        ),
                        second: log,
                      );
                    }
                    return DeskSplit(
                      id: 'below',
                      reset: widget.reset,
                      axis: Axis.vertical,
                      initial: .71,
                      minFirst: 155,
                      minSecond: 112,
                      first: video,
                      second: log,
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  });
}

class _DueLabel extends StatefulWidget {
  const _DueLabel(this.due);
  final (String, String) due;
  @override
  State<_DueLabel> createState() => _DueState();
}

class _DueState extends State<_DueLabel> {
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (name, raw) = widget.due;
    final date = DateTime.tryParse(raw)?.toLocal();
    final delta = date?.difference(DateTime.now());
    final suffix = delta == null
        ? ''
        : delta.isNegative
        ? '  ·  已到时'
        : '  ·  ${delta.toString().split(".").first} 后';
    return Tooltip(
      message: raw,
      child: Text(
        '下次定时　${date?.toString().substring(11, 16) ?? raw} $name$suffix',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12, color: muted(context)),
      ),
    );
  }
}
