part of 'log_center_panel.dart';

class _LiveLog extends StatefulWidget {
  const _LiveLog({required this.controller, required this.expand, this.lookup});
  final ScriptLogBrowserController controller;
  final VoidCallback expand;
  final VoidCallback? Function(String)? lookup;
  @override
  State<_LiveLog> createState() => _LiveLogState();
}

class _LiveLogState extends State<_LiveLog> {
  final scroll = ScrollController();
  bool search = false;
  String query = '';
  LogTopic topic = LogTopic.all;
  List<ScriptLogLine>? frozen;
  static final entry = RegExp(
    r'^(?:(?:\d\d-)?\d\d-\d\d )?(\d\d:\d\d:\d\d)(?:\.\d+)?\s*\|\s*(DEBUG|INFO|WARNING|ERROR|CRITICAL)\s*\|\s*(.*)$',
  );
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  void pause() {
    setState(
      () => frozen = frozen == null ? widget.controller.lines.toList() : null,
    );
    if (frozen == null && scroll.hasClients) scroll.jumpTo(0);
  }

  Widget line(BuildContext c, LogRow row) {
    final raw = row.line.text;
    final fields = entry.firstMatch(raw);
    final time = fields?[1] ?? row.line.continuedTime;
    final body = fields?[3] ?? raw;
    final (kind, color) = switch (fields?[2] ?? row.line.continuedLevel) {
      'WARNING' => ('警告', Colors.deepOrange),
      'ERROR' || 'CRITICAL' => ('错误', Colors.redAccent),
      'DEBUG' => ('调试', muted(c)),
      _ when body.contains('Click ') => ('点击', accent(c)),
      _ when body.contains('完成') => ('完成', mint),
      _ when body.contains('识别') => ('识别', Colors.deepPurpleAccent),
      _ => ('信息', muted(c)),
    };
    final replay = widget.lookup?.call(raw);
    return InkWell(
      onTap:
          replay ??
          () => showDialog<void>(
            context: c,
            builder: (ctx) => AlertDialog(
              title: Text('$time  $kind'),
              content: SingleChildScrollView(
                child: SelectableText(
                  [raw, row.line.detail].where((s) => s.isNotEmpty).join('\n'),
                ),
              ),
            ),
          ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (time.isNotEmpty)
              SizedBox(
                width: 68,
                child: Text(
                  time,
                  style: TextStyle(
                    fontFamily: 'Consolas',
                    fontSize: 12,
                    color: muted(c),
                    height: 1.5,
                  ),
                ),
              ),
            SizedBox(
              width: 35,
              child: Text(
                kind,
                style: TextStyle(
                  color: color,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ),
            Flexible(
              child: Text(
                body,
                style: const TextStyle(fontSize: 12, height: 1.5),
              ),
            ),
            if (replay != null)
              Icon(Icons.photo_camera_outlined, size: 16, color: accent(c)),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 10, 8),
      child: Column(
        children: [
          Row(
            children: [
              if (search)
                Expanded(
                  child: TextField(
                    autofocus: true,
                    style: const TextStyle(fontSize: 12),
                    decoration: const InputDecoration(
                      hintText: '搜索实时日志',
                      contentPadding: EdgeInsets.all(7),
                    ),
                    onChanged: (v) => setState(() => query = v),
                  ),
                )
              else
                Expanded(
                  child: Row(
                    children: [
                      const Flexible(
                        child: Text(
                          '实时日志',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                      const SizedBox(width: 7),
                      Obx(
                        () => dot(
                          controller.streamStatus.value ==
                                  ScriptLogStreamStatus.connected &&
                              frozen == null,
                        ),
                      ),
                    ],
                  ),
                ),
              PopupMenuButton<LogTopic>(
                tooltip: '过滤日志',
                initialValue: topic,
                onSelected: (v) => setState(() => topic = v),
                itemBuilder: (_) => [
                  for (final v in LogTopic.values)
                    PopupMenuItem(value: v, child: Text(v.label)),
                ],
                child: Glass(
                  radius: 22,
                  flat: true,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Text(topic.label, style: const TextStyle(fontSize: 12)),
                      const Icon(Icons.expand_more, size: 14),
                    ],
                  ),
                ),
              ),
              GIcon(
                search ? Icons.close : Icons.search_rounded,
                '搜索日志',
                () => setState(() {
                  search = !search;
                  query = '';
                }),
              ),
              GIcon(
                frozen != null ? Icons.play_arrow_rounded : Icons.pause_rounded,
                frozen == null ? '暂停日志显示' : '继续跟随',
                pause,
              ),
              GIcon(Icons.fullscreen_rounded, '打开日志中心', widget.expand),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: Obx(() {
              final error = controller.infoError.value;
              final lines = frozen ?? controller.lines.toList();
              final rows = LogProjection(
                lines,
                LogMode.standard,
                LogFilter(query: query, topic: topic, fold: false),
                <String>{},
              ).rows;
              if (rows.isEmpty) {
                return Center(
                  child: Text(
                    error.isNotEmpty
                        ? error
                        : lines.isEmpty
                        ? '等待运行日志'
                        : '没有匹配的日志',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                );
              }
              return NotificationListener<ScrollNotification>(
                onNotification: (n) {
                  if (n is ScrollUpdateNotification &&
                      n.dragDetails != null &&
                      n.metrics.pixels > 10 &&
                      frozen == null) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted && frozen == null) pause();
                    });
                  }
                  return false;
                },
                child: Scrollbar(
                  controller: scroll,
                  child: ListView.builder(
                    controller: scroll,
                    reverse: true,
                    padding: const EdgeInsets.only(right: 8),
                    itemCount: rows.length,
                    itemBuilder: (c, i) => line(c, rows[rows.length - i - 1]),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
