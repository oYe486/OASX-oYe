import 'dart:async';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'glass.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:get_storage/get_storage.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/modules/log/log_browser_models.dart';
import 'package:oasx/utils/diagnostic_files_io.dart'
    if (dart.library.html) 'package:oasx/utils/diagnostic_files_web.dart';
import 'package:oasx/utils/platform_utils.dart';
import 'resizable_desk.dart';
part 'diagnostic_options.dart';
part 'diagnostic_export.dart';

const reviewStates = ['待处理', '已修复', '已忽略'];
String _shortTime(String value) =>
    value.length >= 19 ? value.substring(11, 19) : value;
String _date(String value) =>
    value.length >= 10 ? value.substring(0, 10) : value;
String _label(Map data) => data['task']?.toString().tr ?? '历史错误';
String _status(Map data) =>
    reviewStates.contains(data['status']) ? data['status'] : '待处理';

Map<String, List<ScriptErrorLogItem>> groupIncidents(
  Iterable<ScriptErrorLogItem> items,
) {
  final groups = <String, List<ScriptErrorLogItem>>{};
  for (final item in items) {
    final d = item.diagnosis;
    final key = d['task'] == null
        ? item.id
        : [item.scriptName, d['task'], d['type'], d['location']].join('|');
    (groups[key] ??= []).add(item);
  }
  return groups;
}

class DiagnosticCenter extends StatefulWidget {
  const DiagnosticCenter({super.key, required this.script});
  final String script;
  @override
  State<DiagnosticCenter> createState() => _DiagnosticState();
}

class _DiagnosticState extends State<DiagnosticCenter> {
  final api = ApiClient();
  final items = <ScriptErrorLogItem>[];
  final images = <String, Future<Uint8List>>{};
  String query = '', scope = '全部状态', date = '', error = '';
  String? cursor;
  bool loading = false, filters = false, markers = true, reviewing = false;
  int requestId = 0, selectionId = 0, index = 0, tab = 0;
  ScriptErrorLogDetail? detail;
  ScriptErrorLogItem? current;
  List<ScriptErrorLogItem> occurrences = [];
  Timer? playing;
  @override
  void initState() {
    super.initState();
    reload();
  }

  @override
  void dispose() {
    playing?.cancel();
    super.dispose();
  }

  Future<void> reload({bool more = false, String? preferred}) async {
    final token = ++requestId;
    setState(() {
      loading = true;
      error = '';
    });
    try {
      final page = await api.getScriptErrorLogs(
        cursor: more ? cursor : null,
        limit: 150,
        date: date.isEmpty ? null : date,
      );
      if (!mounted || token != requestId) return;
      setState(() {
        if (!more) items.clear();
        final seen = items.map((e) => e.id).toSet();
        items.addAll(page.items.where((e) => seen.add(e.id)));
        cursor = page.hasMore ? page.nextCursor : null;
        loading = false;
      });
      selectVisible(preferred ?? current?.id);
    } catch (_) {
      if (mounted && token == requestId) {
        setState(() {
          loading = false;
          error = '无法读取错误记录，请检查后端服务';
        });
      }
    }
  }

  Map<String, List<ScriptErrorLogItem>> get groups => groupIncidents(
    items.where((e) {
      final d = e.diagnosis;
      if (scope == '已收藏' && d['favorite'] != true) return false;
      if (reviewStates.contains(scope) && scope != _status(d)) return false;
      return [
        e.scriptName,
        _label(d),
        d['type'],
        d['location'],
        e.time,
      ].join(' ').toLowerCase().contains(query);
    }),
  );
  void selectVisible([String? id]) {
    final values = groups.values;
    if (values.isEmpty) {
      playing?.cancel();
      selectionId++;
      images.clear();
      setState(() {
        current = null;
        detail = null;
        occurrences = [];
      });
      return;
    }
    final group = values.firstWhere(
      (g) => g.any((e) => e.id == id),
      orElse: () => values.first,
    );
    select(
      group,
      group.firstWhere((e) => e.id == id, orElse: () => group.first),
    );
  }

  Future<void> select(
    List<ScriptErrorLogItem> group,
    ScriptErrorLogItem item,
  ) async {
    playing?.cancel();
    playing = null;
    images.clear();
    final token = ++selectionId;
    setState(() {
      current = item;
      occurrences = group;
      detail = null;
      index = 0;
      error = '';
    });
    try {
      final value = await api.getScriptErrorLogDetail(
        item.id,
        logLimitBytes: 1048576,
      );
      if (value.id != item.id) throw StateError('记录不可用');
      if (mounted && token == selectionId) {
        setState(() {
          detail = value;
          index = value.images.isEmpty ? 0 : value.images.length - 1;
        });
      }
    } catch (_) {
      if (mounted && token == selectionId) {
        setState(() => error = '读取详情失败，请刷新后重试');
      }
    }
  }

  Future<Uint8List> image(String name) => images.putIfAbsent(name, () async {
    final result = await api.getScriptErrorImage(detail!.id, name);
    if (result.bytes.isEmpty) throw StateError('未收到图片');
    return result.bytes;
  });
  Future<void> review({String? status, bool? favorite}) async {
    final item = detail!;
    setState(() => reviewing = true);
    try {
      final response = await api.diagnosticsRequest(
        'errors/${Uri.encodeComponent(item.id)}/review',
        data: {
          'status': status ?? _status(item.diagnosis),
          'favorite': favorite ?? item.diagnosis['favorite'] == true,
        },
      );
      if (!mounted) return;
      for (final e in items.where((e) => e.id == item.id)) {
        e.diagnosis.addAll(response);
      }
      item.diagnosis.addAll(response);
      if (detail == item) selectVisible(item.id);
    } catch (_) {
      if (mounted) notice('标记保存失败，请检查后端版本');
    } finally {
      if (mounted) setState(() => reviewing = false);
    }
  }

  void notice(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));
  void move(int value) {
    playing?.cancel();
    setState(() {
      playing = null;
      index = value;
    });
  }

  void play() {
    if (playing != null) {
      move(index);
      return;
    }
    if (index == detail!.images.length - 1) index = 0;
    setState(
      () =>
          playing = Timer.periodic(const Duration(milliseconds: 1150), (timer) {
            if (!mounted || detail == null) {
              timer.cancel();
              return;
            }
            setState(() {
              index++;
              if (index >= detail!.images.length - 1) {
                timer.cancel();
                playing = null;
              }
            });
          }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = detail;
    final empty = Center(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Text(
          error.isNotEmpty
              ? error
              : loading
              ? '加载中…'
              : '暂无匹配的错误记录',
        ),
      ),
    );
    final placeholder = current != null && error.isEmpty
        ? const Center(child: CircularProgressIndicator())
        : empty;
    return Column(
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              '错误诊断',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontSize: 19),
            ),
            IconButton(
              tooltip: '刷新记录',
              onPressed: loading ? null : () => reload(),
              icon: const Icon(Icons.refresh),
            ),
            OutlinedButton.icon(
              onPressed: widget.script.isEmpty
                  ? null
                  : () => showDialog<void>(
                      context: context,
                      builder: (_) => _CacheOptions(script: widget.script),
                    ),
              icon: const Icon(Icons.tune, size: 18),
              label: Text('保存设置 · ${widget.script}'),
            ),
            FilledButton.icon(
              onPressed: data == null
                  ? null
                  : () async {
                      move(index);
                      await showDialog<void>(
                        context: context,
                        builder: (_) => _Export(detail: data, load: image),
                      );
                    },
              icon: const Icon(Icons.folder_zip_outlined, size: 18),
              label: Text(
                data != null && data.images.isEmpty ? '打包错误日志' : '打包日志和截图',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Expanded(
          child: ResizableDesk(
            name: 'errors',
            defaults: const [.23, .30],
            minimum: const [190, 300, 232],
            compactIndex: current == null ? 0 : 1,
            left: Glass(flat: true, child: records()),
            middle: Glass(
              flat: true,
              child: data == null ? placeholder : scene(data),
            ),
            right: Glass(
              flat: true,
              solid: true,
              child: data == null ? placeholder : report(data),
            ),
          ),
        ),
      ],
    );
  }

  Widget records() {
    final list = groups.values.toList();
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 6),
      child: Column(
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '错误记录',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              TextButton(
                onPressed: () => setState(() => filters = !filters),
                child: Text(scope == '全部状态' && date.isEmpty ? '筛选' : '已筛选'),
              ),
            ],
          ),
          TextField(
            style: const TextStyle(fontSize: 13),
            decoration: const InputDecoration(
              hintText: '任务、配置或异常',
              prefixIcon: Icon(Icons.search, size: 17),
            ),
            onChanged: (v) {
              setState(() => query = v.trim().toLowerCase());
              selectVisible(current?.id);
            },
          ),
          if (filters) ...[
            DropdownButton<String>(
              isExpanded: true,
              value: scope,
              items: [
                for (final s in ['全部状态', ...reviewStates, '已收藏'])
                  DropdownMenuItem(value: s, child: Text(s)),
              ],
              onChanged: (v) {
                if (v != null) {
                  scope = v;
                  selectVisible();
                }
              },
            ),
            TextButton(
              onPressed: () async {
                if (date.isNotEmpty) {
                  date = '';
                  reload();
                  return;
                }
                final picked = await showDatePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (picked != null && mounted) {
                  date = _date(picked.toIso8601String());
                  reload();
                }
              },
              child: Text(date.isEmpty ? '选择日期' : '$date × 清除'),
            ),
          ],
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                for (final g in list)
                  Builder(
                    builder: (context) {
                      final selected = g.any((e) => e.id == current?.id);
                      final item = selected ? current! : g.first;
                      final d = item.diagnosis;
                      return Material(
                        color: selected
                            ? colors.primary.withValues(alpha: .13)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(15),
                        child: InkWell(
                          onTap: () => select(g, item),
                          child: Padding(
                            padding: const EdgeInsets.all(11),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${d['favorite'] == true ? '★ ' : ''}${_label(d)}',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      _status(d),
                                      style: TextStyle(
                                        color: _status(d) == '待处理'
                                            ? colors.error
                                            : colors.primary,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${item.scriptName ?? '历史'} · ${d['type'] ?? '日志'}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                const SizedBox(height: 5),
                                Text(
                                  '${_date(item.time)}  ${_shortTime(item.time)}  ×${g.length}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                if (cursor != null)
                  TextButton(
                    onPressed: loading ? null : () => reload(more: true),
                    child: const Text('加载更早的记录'),
                  ),
                if (list.isEmpty) Text(error.isEmpty ? '暂无记录' : error),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Map frame(ScriptErrorLogDetail d, int i) {
    final rows = d.diagnosis['frames'] as List? ?? [];
    return rows.whereType<Map>().firstWhere(
      (r) => r['name'] == d.images[i].name,
      orElse: () => {},
    );
  }

  Widget scene(ScriptErrorLogDetail d) {
    final count = d.images.length;
    final rows = d.diagnosis['events'] as List? ?? [];
    return Padding(
      padding: const EdgeInsets.all(10),
      child: ListView(
        children: [
          Row(
            children: [
              const Text('异常现场', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(width: 10),
              Expanded(
                child: DropdownButton<String>(
                  value: d.id,
                  isExpanded: true,
                  items: [
                    for (final item in occurrences)
                      DropdownMenuItem(
                        value: item.id,
                        child: Text(
                          '${_date(item.time)}  ${_shortTime(item.time)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      select(
                        occurrences,
                        occurrences.firstWhere((e) => e.id == v),
                      );
                    }
                  },
                ),
              ),
              IconButton(
                tooltip: '收藏后永久保留',
                onPressed: reviewing
                    ? null
                    : () => review(favorite: d.diagnosis['favorite'] != true),
                icon: Icon(
                  d.diagnosis['favorite'] == true
                      ? Icons.bookmark
                      : Icons.bookmark_outline,
                ),
              ),
            ],
          ),
          if (count == 0)
            const Padding(
              padding: EdgeInsets.all(28),
              child: Center(child: Text('本次未取得有效截图，仍可查看日志')),
            ),
          if (count > 0) ...[
            _Picture(
              bytes: image(d.images[index].name),
              frame: markers ? frame(d, index) : const {},
              onZoom: () => move(index),
            ),
            Row(
              children: [
                IconButton(
                  onPressed: index == 0 ? null : () => move(index - 1),
                  icon: const Icon(Icons.skip_previous),
                ),
                IconButton(
                  onPressed: count < 2 ? null : play,
                  icon: Icon(playing != null ? Icons.pause : Icons.play_arrow),
                ),
                Expanded(
                  child: Slider(
                    value: index.toDouble(),
                    max: (count - 1).toDouble(),
                    divisions: count > 1 ? count - 1 : null,
                    onChanged: count > 1 ? (v) => move(v.round()) : null,
                  ),
                ),
                IconButton(
                  onPressed: index + 1 == count ? null : () => move(index + 1),
                  icon: const Icon(Icons.skip_next),
                ),
                Text('${index + 1}/$count'),
              ],
            ),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    '截图时间轴',
                    style: TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Checkbox(
                  value: markers,
                  onChanged: (v) => setState(() => markers = v!),
                ),
                const Text('标记位置', style: TextStyle(fontSize: 12)),
              ],
            ),
            for (int i = 0; i < count; i++)
              Builder(
                builder: (context) {
                  final row = frame(d, i);
                  final action = row['action'] ?? row['match'];
                  const labels = {
                    'action': '关键操作',
                    'page': '页面变化',
                    'recent': '最近现场',
                    'last': '最后画面',
                  };
                  return ListTile(
                    dense: true,
                    selected: i == index,
                    selectedTileColor: Theme.of(
                      context,
                    ).colorScheme.primaryContainer,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 9),
                    onTap: () => move(i),
                    title: Text(
                      row.isEmpty
                          ? d.images[i].name
                          : '${_shortTime(row['time'])}    ${labels[row['kind']] ?? ''}   ${action?['name'] ?? ''}',
                    ),
                  );
                },
              ),
          ],
          if (rows.isNotEmpty)
            ExpansionTile(
              title: Text('操作与识别记录 · ${rows.length}'),
              children: [
                for (final r in rows.whereType<Map>())
                  ListTile(
                    dense: true,
                    title: Text(
                      "${_shortTime(r['time'])}  ${r['kind']}  ${r['name']} ${r['coords']} ${r['score'] == null ? '' : '匹配度 ${(r['score'] * 100).toStringAsFixed(1)}%'}",
                    ),
                    onTap: () {
                      for (int i = 0; i < count; i++) {
                        if (frame(d, i)['time'] == r['frame']) {
                          move(i);
                          return;
                        }
                      }
                      notice('该操作对应的画面已被轮换');
                    },
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget report(ScriptErrorLogDetail d) {
    final meta = d.diagnosis;
    final environment = meta['environment'] as Map? ?? {};
    final log = d.log.content;
    final text = [
      log.isEmpty ? '无日志内容' : log,
      meta['stack']?.toString().trim().isNotEmpty == true
          ? meta['stack'].toString()
          : '未单独记录堆栈，请查看日志',
      [
        '配置   ${d.scriptName ?? '历史记录'}',
        '截图   ${d.images.length} 张',
        for (final e in environment.entries) '${e.key}   ${e.value}',
      ].join('\n'),
    ][tab];
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  '错误详情',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              DropdownButton<String>(
                value: _status(meta),
                items: [
                  for (final s in reviewStates)
                    DropdownMenuItem(
                      value: s,
                      child: Text(s, style: const TextStyle(fontSize: 13)),
                    ),
                ],
                onChanged: reviewing ? null : (v) => review(status: v),
              ),
            ],
          ),
          if (meta['type'] != null)
            Text(
              '${_label(meta)} · ${meta['type']}',
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (meta['message'] != null)
            Text(meta['message'], maxLines: 3, overflow: TextOverflow.ellipsis),
          if (meta['location'] != null)
            Text(
              meta['location'],
              style: Theme.of(context).textTheme.bodySmall,
            ),
          Row(
            children: [
              for (int i = 0; i < 3; i++)
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      backgroundColor: i == tab
                          ? Theme.of(context).colorScheme.primaryContainer
                          : null,
                    ),
                    onPressed: () => setState(() => tab = i),
                    child: Text(['日志', '堆栈', '环境'][i]),
                  ),
                ),
            ],
          ),
          if (tab == 0 && d.log.truncated) const Text('仅显示末尾内容，打包包含完整的错误文件。'),
          Expanded(
            child: ListView.builder(
              key: ValueKey('${d.id}-$tab'),
              reverse: tab == 0,
              itemCount: (text.length / 2000).ceil(),
              itemBuilder: (_, i) {
                final start =
                    (tab == 0 ? (text.length - 1) ~/ 2000 - i : i) * 2000;
                return SelectableText(
                  text.substring(start, (start + 2000).clamp(0, text.length)),
                  style: const TextStyle(fontSize: 12, height: 1.6),
                );
              },
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(
                  ClipboardData(
                    text:
                        '${_label(meta)}  ${d.time}\n${meta['type'] ?? ''} ${meta['message'] ?? ''}\n${meta['stack'] ?? ''}\n${log.substring(log.length > 1600 ? log.length - 1600 : 0)}',
                  ),
                );
                if (mounted) notice('错误摘要已复制');
              },
              icon: const Icon(Icons.copy, size: 16),
              label: const Text('复制摘要'),
            ),
          ),
        ],
      ),
    );
  }
}

class _Picture extends StatelessWidget {
  const _Picture({required this.bytes, this.frame = const {}, this.onZoom});
  final Future<Uint8List> bytes;
  final Map frame;
  final VoidCallback? onZoom;
  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: 16 / 9,
    child: FutureBuilder<Uint8List>(
      key: ObjectKey(bytes),
      future: bytes,
      builder: (context, value) {
        if (value.hasError) return const Center(child: Text('无法读取截图'));
        if (!value.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final picture = Stack(
          fit: StackFit.expand,
          children: [
            Image.memory(
              value.data!,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => const Center(child: Text('图片格式无效')),
            ),
            CustomPaint(painter: _Markers(frame)),
          ],
        );
        return GestureDetector(
          onTap: () {
            onZoom?.call();
            showDialog<void>(
              context: context,
              builder: (ctx) => Dialog(
                child: Stack(
                  children: [
                    InteractiveViewer(
                      maxScale: 6,
                      child: Center(
                        child: AspectRatio(aspectRatio: 16 / 9, child: picture),
                      ),
                    ),
                    Positioned(
                      top: 5,
                      right: 5,
                      child: IconButton.filled(
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(15),
            child: picture,
          ),
        );
      },
    ),
  );
}

class _Markers extends CustomPainter {
  _Markers(this.frame);
  final Map frame;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final roi = frame['match']?['coords'] as List?;
    final point = frame['action']?['coords'] as List?;
    if (roi != null && roi.length == 4) {
      canvas.drawRect(
        Rect.fromLTWH(
          roi[0] * size.width / 1280,
          roi[1] * size.height / 720,
          roi[2] * size.width / 1280,
          roi[3] * size.height / 720,
        ),
        p..color = Colors.amber,
      );
    }
    if (point != null && point.length >= 2) {
      final a = Offset(
        point[0] * size.width / 1280,
        point[1] * size.height / 720,
      );
      canvas.drawCircle(a, 10, p..color = Colors.white);
      canvas.drawCircle(a, 7, p..color = Colors.red);
      if (point.length == 4) {
        canvas.drawLine(
          a,
          Offset(point[2] * size.width / 1280, point[3] * size.height / 720),
          p,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_Markers old) => old.frame != frame;
}
