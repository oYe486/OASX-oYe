part of 'diagnostic_center.dart';

class _Export extends StatefulWidget {
  const _Export({required this.detail, required this.load});
  final ScriptErrorLogDetail detail;
  final Future<Uint8List> Function(String) load;
  @override
  State<_Export> createState() => _ExportState();
}

class _ExportState extends State<_Export> {
  ScriptErrorLogDetail get d => widget.detail;
  late final names = d.images.map((e) => e.name).toList();
  late final included = names.toSet();
  late int index = names.length - 1;
  String? saved;
  String feedback = '';
  bool busy = false;
  void change(void Function() action) {
    setState(() {
      action();
      saved = null;
      feedback = '';
    });
  }

  Future<void> export(bool copy) async {
    if (busy) return;
    setState(() {
      busy = true;
      feedback = '正在本地打包…';
    });
    try {
      if (saved == null || kIsWeb) {
        final api = ApiClient();
        bool mask = true;
        if (d.scriptName != null && d.diagnosis['source'] != 'frontend') {
          try {
            mask =
                (await api.diagnosticsRequest(
                  'diagnostics/settings/${Uri.encodeComponent(d.scriptName!)}',
                ))['mask_export'] !=
                false;
          } catch (_) {
            mask = true;
          }
        }
        final bytes = await api.errorArchive(
          d.id,
          names.where(included.contains).toList(),
          mask,
        );
        final task = _label(
          d.diagnosis,
        ).replaceAll(RegExp(r'[^a-zA-Z0-9_一-龥-]'), '_');
        saved = await storeBundle(
          bytes,
          'OASX_${task}_${d.timestampMs}_${DateTime.now().microsecondsSinceEpoch}.zip',
        );
      }
      if (!mounted) return;
      final copied = await deliverBundle(saved!, copy);
      feedback = kIsWeb
          ? '已开始下载'
          : copied
          ? '压缩包已复制，可直接粘贴。\n$saved'
          : copy
          ? '剪贴板不可用，请打开文件夹手动复制。\n$saved'
          : '已保存至 $saved';
    } catch (_) {
      feedback = saved == null
          ? '打包失败，请检查后端版本、文件权限或减少截图。'
          : '无法打开或复制文件，请检查 $saved';
      saved = null;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final files = ListView(
      children: [
        ListTile(
          selected: index < 0,
          selectedTileColor: c.primaryContainer,
          leading: const Icon(Icons.description_outlined),
          title: const Text('log.txt'),
          subtitle: const Text('错误日志与堆栈'),
          onTap: () => setState(() => index = -1),
        ),
        if (names.isNotEmpty)
          Row(
            children: [
              Expanded(
                child: Text('现场截图  ${included.length} / ${names.length}'),
              ),
              TextButton(
                onPressed: busy
                    ? null
                    : () => change(() {
                        if (included.isEmpty) {
                          included.addAll(names);
                        } else {
                          included.clear();
                        }
                      }),
                child: Text(included.isEmpty ? '全选' : '排除全部'),
              ),
            ],
          ),
        for (int i = 0; i < names.length; i++)
          Row(
            children: [
              Checkbox(
                value: included.contains(names[i]),
                onChanged: busy
                    ? null
                    : (v) => change(() {
                        if (v == true) {
                          included.add(names[i]);
                        } else {
                          included.remove(names[i]);
                        }
                      }),
              ),
              Expanded(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                  selected: i == index,
                  selectedTileColor: c.primaryContainer,
                  leading: SizedBox(
                    width: 54,
                    child: FutureBuilder<Uint8List>(
                      future: widget.load(names[i]),
                      builder: (_, v) => v.hasData
                          ? Image.memory(
                              v.data!,
                              fit: BoxFit.contain,
                              cacheWidth: 120,
                              errorBuilder: (_, __, ___) =>
                                  const Icon(Icons.broken_image),
                            )
                          : const Icon(Icons.image_outlined),
                    ),
                  ),
                  title: Text(names[i], style: const TextStyle(fontSize: 12)),
                  onTap: () => setState(() => index = i),
                ),
              ),
            ],
          ),
        if (names.isEmpty) const Text('本次无有效截图，将仅打包日志。'),
      ],
    );
    final preview = index < 0
        ? SingleChildScrollView(child: SelectableText(d.log.content))
        : Center(child: _Picture(bytes: widget.load(names[index])));
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1020, maxHeight: 720),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '本地压缩包 · ${_label(d.diagnosis)}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    onPressed: busy ? null : () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: LayoutBuilder(
                  builder: (_, box) => box.maxWidth < 620
                      ? Column(
                          children: [
                            Expanded(child: files),
                            Expanded(child: preview),
                          ],
                        )
                      : Row(
                          children: [
                            SizedBox(width: 292, child: files),
                            const VerticalDivider(width: 25),
                            Expanded(child: preview),
                          ],
                        ),
                ),
              ),
              const Divider(),
              Align(
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  feedback.isEmpty
                      ? '仅包含本次错误日志和勾选的原始截图。复制前请检查昵称、聊天等隐私内容。'
                      : feedback,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              Wrap(
                spacing: 8,
                children: [
                  if (!kIsWeb)
                    OutlinedButton.icon(
                      onPressed: busy ? null : () => export(false),
                      icon: const Icon(Icons.folder_open),
                      label: const Text('打开文件夹'),
                    ),
                  if (kIsWeb || PlatformUtils.isWindows)
                    FilledButton.icon(
                      onPressed: busy ? null : () => export(true),
                      icon: const Icon(Icons.folder_zip_outlined),
                      label: const Text(kIsWeb ? '下载压缩包' : '复制压缩包'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
