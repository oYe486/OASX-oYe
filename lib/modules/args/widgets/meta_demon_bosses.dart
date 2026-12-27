part of args;

/// Structured value shared with MetaDemonLineups.specific_bosses.
class MetaDemonBossesEditor extends StatefulWidget {
  const MetaDemonBossesEditor({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final dynamic value;
  final ValueChanged<List<dynamic>> onChanged;

  static const fieldLabels = {
    'enable': '切换御魂', 'preset_enable': '同时切换预设',
    'common_stars': '一至四星通用阵容', 'five_stars': '五星通用阵容',
    'six_stars': '六星通用阵容', 'specific_bosses': '特定鬼王',
    'green_enable': '通用阵容绿标队友', 'green_mark': '通用绿标队友位置',
  };

  static const allyPositions = {
    'green_left1': '从左第一个', 'green_left2': '从左第二个',
    'green_left3': '从左第三个', 'green_left4': '从左第四个',
    'green_left5': '从左第五个',
  };

  static Map<String, dynamic> emptyAttack() => {
    'lineup': '',
    'powerful': false,
    'mark_main': false,
    'green_enable': false,
    'green_mark': 'green_left1',
  };
  static Map<String, dynamic> emptyBoss() => {
    'boss_name': '',
    'attack_count': 1,
    'first_attack': emptyAttack(),
    'second_attack': emptyAttack(),
  };

  static String? validate(dynamic value) {
    if (value is! List) return '特定鬼王配置必须是列表';
    final names = <String>{};
    for (final entry in value.asMap().entries) {
      final item = entry.value;
      final row = '第${entry.key + 1}项';
      if (item is! Map) return '特定鬼王配置格式错误';
      final name = (item['boss_name'] ?? '').toString().replaceAll(' ', '');
      if (name.isEmpty) return '$row：请填写鬼王完整名称';
      final boss = '$row（$name）';
      if (!names.add(name)) return '$boss：特定鬼王名称不能重复';
      if (![1, 2].contains(item['attack_count'])) return '$boss：进攻次数只能是一次或两次';
      for (final key in ['first_attack', 'second_attack']) {
        final label = key == 'first_attack' ? '第一次进攻' : '第二次进攻';
        final location = '$boss$label';
        final attack = item[key];
        if (attack is! Map) return '$location：请配置进攻阵容';
        if (attack.containsKey('green_mark') &&
            !allyPositions.containsKey(attack['green_mark'])) {
          return '$location：请选择有效的绿标队友位置';
        }
        final lineup = (attack['lineup'] ?? '')
            .toString()
            .replaceAll('，', ',')
            .trim();
        if (lineup.isNotEmpty &&
            (lineup.split(',').length != 2 ||
                lineup.split(',').any((s) => s.trim().isEmpty))) {
          return '$location：阵容格式为 分组名,队伍名（例如：活动,群体通用），或留空沿用通用阵容';
        }
      }
    }
    return null;
  }

  @override
  State<MetaDemonBossesEditor> createState() => _MetaDemonBossesEditorState();
}

class _MetaDemonBossesEditorState extends State<MetaDemonBossesEditor> {
  late List<dynamic> _items;
  final _rowIds = <int>[];
  int _nextId = 0;

  List<dynamic> _clone(dynamic value) =>
      jsonDecode(jsonEncode(value is List ? value : [])) as List<dynamic>;

  @override
  void initState() {
    super.initState();
    _items = _clone(widget.value);
    _rowIds.addAll(List.generate(_items.length, (_) => _nextId++));
  }

  @override
  void didUpdateWidget(covariant MetaDemonBossesEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (jsonEncode(widget.value) != jsonEncode(_items)) {
      _items = _clone(widget.value);
      _rowIds.clear();
      _rowIds.addAll(List.generate(_items.length, (_) => _nextId++));
    }
  }

  void _change(VoidCallback change) {
    setState(change);
    widget.onChanged(_clone(_items));
  }

  Widget _attack(int index, String key, String label) {
    final attack = _items[index][key] as Map;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.titleSmall),
        _BossPlanText(
          key: ValueKey('lineup-${_rowIds[index]}-$key'),
          value: (attack['lineup'] ?? '').toString(),
          label: '阵容（分组名,队伍名）',
          helper: '留空沿用该星级通用阵容',
          onChanged: (value) => _change(() => attack['lineup'] = value),
        ),
        Wrap(
          spacing: 16,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<bool>(
                initialValue: attack['powerful'] == true,
                decoration: const InputDecoration(labelText: '进攻方式'),
                items: const [
                  DropdownMenuItem(value: false, child: Text('普通追击')),
                  DropdownMenuItem(value: true, child: Text('强力追击')),
                ],
                onChanged: (value) =>
                    _change(() => attack['powerful'] = value ?? false),
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  value: attack['mark_main'] == true,
                  onChanged: (value) =>
                      _change(() => attack['mark_main'] = value ?? false),
                ),
                const Text('标记主怪'),
              ],
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Checkbox(
                  key: ValueKey('green-enable-${_rowIds[index]}-$key'),
                  value: attack['green_enable'] == true,
                  onChanged: (value) =>
                      _change(() => attack['green_enable'] = value ?? false),
                ),
                const Text('绿标队友'),
              ],
            ),
            SizedBox(
              width: 170,
              child: DropdownButtonFormField<String>(
                key: ValueKey('green-mark-${_rowIds[index]}-$key'),
                initialValue: MetaDemonBossesEditor.allyPositions.containsKey(attack['green_mark'])
                    ? attack['green_mark'] as String : 'green_left1',
                decoration: const InputDecoration(labelText: '绿标队友位置'),
                items: [
                  for (final entry in MetaDemonBossesEditor.allyPositions.entries)
                    DropdownMenuItem(value: entry.key, child: Text(entry.value)),
                ],
                onChanged: attack['green_enable'] == true
                    ? (value) => _change(() => attack['green_mark'] = value ?? 'green_left1')
                    : null,
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('按鬼王完整名称精确匹配，优先于星级通用阵容。两次后仍存活时用第二次配置补打一次。'),
        for (var i = 0; i < _items.length; i++)
          Card(
            key: ValueKey('boss-${_rowIds[i]}'),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('特定鬼王 ${i + 1}')),
                      IconButton(
                        tooltip: '删除特定鬼王',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => _change(() {
                          _items.removeAt(i);
                          _rowIds.removeAt(i);
                        }),
                      ),
                    ],
                  ),
                  _BossPlanText(
                    key: ValueKey('name-${_rowIds[i]}'),
                    value: (_items[i]['boss_name'] ?? '').toString(),
                    label: '鬼王完整名称',
                    onChanged: (value) =>
                        _change(() => _items[i]['boss_name'] = value),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    initialValue: _items[i]['attack_count'] as int? ?? 1,
                    decoration: const InputDecoration(labelText: '进攻次数'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('一次')),
                      DropdownMenuItem(value: 2, child: Text('两次')),
                    ],
                    onChanged: (value) =>
                        _change(() => _items[i]['attack_count'] = value ?? 1),
                  ),
                  const SizedBox(height: 12),
                  _attack(i, 'first_attack', '第一次进攻'),
                  if (_items[i]['attack_count'] == 2) ...[
                    const Divider(height: 24),
                    _attack(i, 'second_attack', '第二次进攻'),
                  ],
                ],
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            key: const ValueKey('add-specific-boss'),
            onPressed: () => _change(() {
              _items.add(MetaDemonBossesEditor.emptyBoss());
              _rowIds.add(_nextId++);
            }),
            icon: const Icon(Icons.add),
            label: const Text('新增特定鬼王'),
          ),
        ),
      ],
    );
  }
}

class _BossPlanText extends StatefulWidget {
  const _BossPlanText({
    super.key,
    required this.value,
    required this.label,
    this.helper,
    required this.onChanged,
  });
  final String value;
  final String label;
  final String? helper;
  final ValueChanged<String> onChanged;
  @override
  State<_BossPlanText> createState() => _BossPlanTextState();
}

class _BossPlanTextState extends State<_BossPlanText> {
  late final TextEditingController _controller;
  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
  }

  @override
  void didUpdateWidget(covariant _BossPlanText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_controller.text != widget.value) _controller.text = widget.value;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextFormField(
    controller: _controller,
    decoration: InputDecoration(
      labelText: widget.label,
      helperText: widget.helper,
    ),
    onChanged: widget.onChanged,
  );
}
