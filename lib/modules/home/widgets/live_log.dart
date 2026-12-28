part of 'log_center_panel.dart';

class _LiveLog extends StatefulWidget {
  const _LiveLog({
    super.key,
    required this.controller,
    required this.expand,
    this.lookup,
  });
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
    r'^(?:(?:\d{4}-)?\d\d-\d\d )?(\d\d:\d\d:\d\d)(?:\.\d+)?\s*\|\s*(DEBUG|INFO|WARNING|ERROR|CRITICAL)\s*\|\s*(.*)$',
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

  static final tag = RegExp(
    r'^\[(空闲|任务|调度|计划|点击|导航|战斗|识别|等待|滑动|路径|组队|启动|手动|恢复)\]\s*',
  );

  Widget line(BuildContext c, LogRow row) {
    final last = row.extra.isEmpty ? row : row.extra.last;
    final raw = last.line.text;
    final fields = entry.firstMatch(raw);
    final time = fields?[1] ?? last.line.continuedTime;
    final body = fields?[3] ?? raw;
    final prefix = tag.firstMatch(body);
    final level = fields?[2] ?? last.line.continuedLevel;
    final dark = night(c);
    final (kind, color) = switch (level) {
      'WARNING' => (
        '警告',
        dark ? const Color(0xffffca89) : const Color(0xff98470b),
      ),
      'CRITICAL' || 'ERROR' => ('错误', Theme.of(c).colorScheme.error),
      'DEBUG' => ('调试', muted(c)),
      _ when prefix != null => (
        prefix[1]!,
        prefix[1] == '空闲' ? muted(c) : accent(c),
      ),
      _ when body.contains('Click ') => ('点击', accent(c)),
      _ when body.contains('完成') => (
        '完成',
        dark ? const Color(0xff85ead0) : const Color(0xff086d56),
      ),
      _ => ('信息', muted(c)),
    };
    final alert = kind == '警告' || kind == '错误';
    final message =
        prefix != null && kind == prefix[1] && prefix.end < body.length
        ? body.substring(prefix.end)
        : body;
    final replay = widget.lookup?.call(raw);
    void details() => showLogCenterCopyDialog(
      c,
      text: [
        for (final r in [row, ...row.extra]) ...[
          r.line.text,
          if (r.line.detail.isNotEmpty && r.line.detail != r.line.text)
            r.line.detail,
        ],
      ].join('\n'),
      onCopy: widget.controller.copyText,
    );
    final keyword = query.trim();
    final spans = <TextSpan>[];
    var offset = 0;
    if (keyword.isNotEmpty) {
      for (final match in RegExp(
        RegExp.escape(keyword),
        caseSensitive: false,
      ).allMatches(message)) {
        if (match.start > offset) {
          spans.add(TextSpan(text: message.substring(offset, match.start)));
        }
        spans.add(
          TextSpan(
            text: match[0],
            style: TextStyle(
              color: accent(c),
              backgroundColor: accent(c).withValues(alpha: .14),
              fontWeight: FontWeight.bold,
            ),
          ),
        );
        offset = match.end;
      }
    }
    if (offset < message.length) {
      spans.add(TextSpan(text: message.substring(offset)));
    }
    final text = Text.rich(
      TextSpan(children: spans),
      maxLines: alert ? null : 3,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 14,
        height: 1.45,
        color: alert ? color : Theme.of(c).colorScheme.onSurface,
      ),
    );
    final meta = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (time.isNotEmpty)
          Text(
            time,
            style: TextStyle(
              fontFamily: 'Segoe UI',
              fontFeatures: const [FontFeature.tabularFigures()],
              fontSize: 12,
              color: muted(c),
            ),
          ),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: .1),
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            kind,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        if (row.extra.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Tooltip(
              message: '查看全部时间记录',
              child: Text(
                '×${row.extra.length + 1}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: accent(c),
                ),
              ),
            ),
          ),
        if (replay != null)
          GIcon(Icons.photo_camera_outlined, '查看对应画面', replay, size: 24),
      ],
    );
    return Material(
      color: alert ? color.withValues(alpha: .085) : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: replay ?? details,
        onLongPress: details,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 5),
          child: LayoutBuilder(
            builder: (c, b) =>
                b.maxWidth < MediaQuery.textScalerOf(c).scale(375)
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [meta, const SizedBox(height: 3), text],
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      meta,
                      const SizedBox(width: 10),
                      Expanded(child: text),
                    ],
                  ),
          ),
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
                constraints: const BoxConstraints(minWidth: 145, maxWidth: 180),
                onSelected: (v) => setState(() => topic = v),
                itemBuilder: (_) => [
                  for (final v in LogTopic.values)
                    glassAction(
                      v,
                      v.label,
                      const [
                        Icons.list_rounded,
                        Icons.task_alt_rounded,
                        Icons.shield_outlined,
                        Icons.route_rounded,
                        Icons.ads_click_rounded,
                        Icons.warning_amber_rounded,
                        Icons.error_outline_rounded,
                      ][v.index],
                      selected: v == topic,
                    ),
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
          const Divider(height: 9),
          if (frozen != null)
            InkWell(
              onTap: pause,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.arrow_downward_rounded,
                      size: 14,
                      color: accent(context),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '已暂停 · 回到最新',
                      style: TextStyle(fontSize: 12, color: accent(context)),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: Obx(() {
              final error = controller.infoError.value;
              final lines = frozen ?? controller.lines.toList();
              final rows = LogProjection(
                lines,
                LogMode.standard,
                LogFilter(query: query, topic: topic),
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
                      n.depth == 0 &&
                      n.metrics.pixels > 10 &&
                      frozen == null) {
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      if (mounted &&
                          frozen == null &&
                          scroll.hasClients &&
                          scroll.offset > 10) {
                        pause();
                      }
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
