part of 'diagnostic_center.dart';

List<int> cacheAllocation(int total, [int? action, int? page]) {
  final a = action ?? total ~/ 3, b = page ?? (total - 1) ~/ 3;
  if (a < 1 || b < 1 || a + b > total - 2) {
    if (total < 4) return [0, 0, total - 1, 1];
    return cacheAllocation(total);
  }
  return [a, b, total - a - b - 1, 1];
}

class _CacheOptions extends StatefulWidget {
  const _CacheOptions({required this.script});
  final String script;
  @override
  State<_CacheOptions> createState() => _CacheOptionsState();
}

class _CacheOptionsState extends State<_CacheOptions> {
  final api = ApiClient();
  String get endpoint =>
      'diagnostics/settings/${Uri.encodeComponent(widget.script)}';
  Map<String, dynamic>? fields;
  bool saving = false;
  bool frontend = GetStorage().read('desk.reportFrontend') != false;
  String error = '';
  late List<int> quota;
  @override
  void initState() {
    super.initState();
    fetch();
  }

  Future<void> fetch() async {
    try {
      final f = await api.diagnosticsRequest(endpoint);
      final int total = f['screenshot_length'];
      quota = cacheAllocation(total, f['action_frames'], f['page_frames']);
      if (total < 4) f['smart_cache'] = false;
      if (mounted) setState(() => fields = f);
    } catch (_) {
      if (mounted) setState(() => error = '无法加载保存设置，请确认后端已更新并已连接。');
    }
  }

  Future<void> save() async {
    setState(() {
      saving = true;
      error = '';
    });
    try {
      final f = fields!;
      if (f['smart_cache'] == true) {
        f['action_frames'] = quota[0];
        f['page_frames'] = quota[1];
      }
      final saved = await api.diagnosticsRequest(endpoint, data: f);
      if (saved['screenshot_length'] != f['screenshot_length']) {
        throw StateError('保存失败');
      }
      if (PlatformUtils.isWindows) {
        await GetStorage().write('desk.reportFrontend', frontend);
      }
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('已保存，脚本重新加载配置后生效')));
    } catch (_) {
      if (mounted) {
        setState(() {
          saving = false;
          error = '保存失败，请检查配置。';
        });
      }
    }
  }

  void adjust(int i, int delta) {
    final indices = [2, 1, 0]..remove(i);
    indices.sort((a, b) => delta * (quota[b] - quota[a]));
    final other = indices.first;
    if (quota[i] + delta > 0 && quota[other] - delta > 0) {
      setState(() {
        quota[i] += delta;
        quota[other] -= delta;
      });
    }
  }

  Widget toggle(String key, String title, [String? tip]) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: tip == null ? null : Text(tip),
    value: fields![key] == true,
    onChanged: (v) => setState(() {
      fields![key] = v;
      if (key == 'smart_cache' && v && fields!['screenshot_length'] < 4) {
        fields!['screenshot_length'] = 10;
        quota = cacheAllocation(10);
      }
    }),
  );
  Widget choice(String key, String title, List<int> list, String unit) {
    final int value = fields![key];
    return Row(
      children: [
        Expanded(child: Text(title)),
        DropdownButton<int>(
          value: value,
          items: [
            for (final n in ({...list, value}.toList()..sort()))
              DropdownMenuItem(value: n, child: Text('$n $unit')),
          ],
          onChanged: (v) => setState(() {
            if (v == null) return;
            fields![key] = v;
            if (key == 'screenshot_length') {
              quota = cacheAllocation(v);
              if (v < 4) fields!['smart_cache'] = false;
            }
          }),
        ),
      ],
    );
  }

  Widget content(Map f) {
    final active = f['save_error'] == true, smart = f['smart_cache'] == true;
    final int n = f['screenshot_length'];
    final colors = [
      Theme.of(context).colorScheme.primary,
      Colors.blue,
      Colors.orange,
      Colors.redAccent,
    ];
    const captions = ['关键操作', '页面变化', '最近现场', '报错现场'];
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          toggle('save_error', '出错时保存日志和截图', '正常运行时仅缓存已有画面，没有截图时仍保存日志。'),
          if (active) ...[
            const Divider(),
            toggle(
              'smart_cache',
              '智能缓存',
              smart ? '自动分配截图名额，固定保留最后一张有效画面。' : '循环保留最近截图。启用智能缓存至少需要 4 张。',
            ),
            choice(
              'screenshot_length',
              '缓存上限',
              smart ? [5, 10, 15, 20] : [1, 5, 10, 15, 20],
              '张',
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '每个脚本约 ${(n * 1280 * 720 * 3 / 1048576).toStringAsFixed(1)} MiB · 按 1280 × 720 RGB 满额估算',
                  ),
                  if (smart) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (int i = 0; i < 4; i++)
                          Expanded(
                            flex: quota[i],
                            child: Container(height: 8, color: colors[i]),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (smart)
              for (int i = 0; i < 4; i++)
                Row(
                  children: [
                    Icon(Icons.circle, size: 11, color: colors[i]),
                    const SizedBox(width: 8),
                    Expanded(child: Text(captions[i])),
                    if (i < 3)
                      IconButton(
                        onPressed: quota[i] <= 1 ? null : () => adjust(i, -1),
                        icon: const Icon(Icons.remove),
                      ),
                    Text('${quota[i]} 张'),
                    IconButton(
                      onPressed: i == 3 || quota[i] >= n - 3
                          ? null
                          : () => adjust(i, 1),
                      icon: Icon(
                        i == 3 ? Icons.lock_outline : Icons.add,
                        size: 20,
                      ),
                    ),
                  ],
                ),
            toggle('dedup_frames', '相似截图去重'),
            toggle('record_actions', '记录点击位置与识别结果'),
            if (f['record_actions'] == true)
              choice('history_seconds', '出错前的操作记录', [30, 60, 120], '秒'),
          ],
          const Divider(),
          choice('retention_days', '普通错误保留时长', [7, 14, 30, 60], '天'),
          Text(
            '同一配置下次保存错误时清理过期记录。收藏、旧版错误和导出的压缩包不自动删除。',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (PlatformUtils.isWindows)
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('记录前端异常（本机全局）'),
              subtitle: const Text('仅在已配置的本地后端目录记录错误类型与代码堆栈，不截图。'),
              value: frontend,
              onChanged: (v) => setState(() => frontend = v),
            ),
          toggle('mask_export', '打包时额外隐藏本机路径和设备标识', '日志始终过滤常见凭据，原始截图需自行检查。'),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('保存设置 · ${widget.script}'),
    content: SizedBox(
      width: 550,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (error.isNotEmpty) Text(error),
          if (fields == null && error.isEmpty)
            const CircularProgressIndicator(),
          if (fields != null)
            Flexible(
              child: AbsorbPointer(absorbing: saving, child: content(fields!)),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: saving ? null : () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: saving || fields == null ? null : save,
        child: const Text('保存设置'),
      ),
    ],
  );
}
