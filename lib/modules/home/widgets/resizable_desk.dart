import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';

/// Each workspace remembers its own proportions. Dragging never writes per pixel.
class ResizableDesk extends StatefulWidget {
  const ResizableDesk({
    super.key,
    required this.name,
    required this.left,
    required this.middle,
    required this.right,
    this.defaults = const [.17, .43],
    this.minimum = const [130, 245, 345],
    this.compactIndex = 1,
  });
  final String name;
  final Widget left, middle, right;
  final List<double> defaults, minimum;
  final int compactIndex;
  @override
  State<ResizableDesk> createState() => _DeskState();
}

class _DeskState extends State<ResizableDesk> {
  final storage = GetStorage();
  List<double>? ratios;
  late int compact;
  String get pref => 'desk.v1.${widget.name}';
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    compact = widget.compactIndex;
    final old = storage.read(pref);
    ratios =
        old is List &&
            old.length == 2 &&
            old.every((v) => v is num && v > 0 && v < 1)
        ? old.map((v) => (v as num).toDouble()).toList()
        : null;
  }

  @override
  void didUpdateWidget(ResizableDesk old) {
    super.didUpdateWidget(old);
    if (old.name != widget.name) {
      load();
    } else if (old.compactIndex != widget.compactIndex) {
      compact = widget.compactIndex;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final panes = [widget.left, widget.middle, widget.right];
    return Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(13),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final min = widget.minimum;
          final room = box.maxWidth - 28;
          if (room < min.reduce((a, b) => a + b)) {
            final labels = widget.name == 'errors'
                ? ['错误记录', '异常现场', '详情']
                : widget.name == 'tasks'
                ? ['分类', '任务目录', '参数']
                : ['分类', '任务队列', '运行记录'];
            return Column(
              children: [
                Wrap(
                  children: [
                    for (int i = 0; i < 3; i++)
                      TextButton(
                        onPressed: () => setState(() => compact = i),
                        style: TextButton.styleFrom(
                          backgroundColor: i == compact
                              ? colors.primaryContainer
                              : null,
                        ),
                        child: Text(labels[i]),
                      ),
                  ],
                ),
                Expanded(
                  child: IndexedStack(index: compact, children: panes),
                ),
              ],
            );
          }
          final values = ratios ?? widget.defaults;
          final l = (room * values[0])
              .clamp(min[0], room - min[1] - min[2])
              .toDouble();
          final r = (room * values[1])
              .clamp(min[2], room - min[1] - l)
              .toDouble();
          Widget divider(bool left) {
            return Tooltip(
              message: '拖动调整栏宽 · 双击重置',
              child: MouseRegion(
                cursor: SystemMouseCursors.resizeColumn,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: () {
                    setState(() => ratios = null);
                    storage.remove(pref);
                  },
                  onHorizontalDragUpdate: (e) {
                    final v = ratios ?? [l / room, r / room];
                    final a = (room * v[0]).clamp(
                      min[0],
                      room - min[1] - min[2],
                    );
                    final b = (room * v[1]).clamp(min[2], room - min[1] - a);
                    setState(
                      () => ratios = left
                          ? [
                              (a + e.delta.dx).clamp(
                                    min[0],
                                    room - min[1] - b,
                                  ) /
                                  room,
                              b / room,
                            ]
                          : [
                              a / room,
                              (b - e.delta.dx).clamp(
                                    min[2],
                                    room - min[1] - a,
                                  ) /
                                  room,
                            ],
                    );
                  },
                  onHorizontalDragEnd: (_) {
                    if (ratios != null) storage.write(pref, ratios);
                  },
                  child: SizedBox(
                    width: 14,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        VerticalDivider(width: 1, color: colors.outlineVariant),
                        Container(
                          width: 4,
                          height: 34,
                          decoration: BoxDecoration(
                            color: colors.outline.withValues(alpha: .52),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(width: l, child: panes[0]),
              divider(true),
              Expanded(child: panes[1]),
              divider(false),
              SizedBox(width: r, child: panes[2]),
            ],
          );
        },
      ),
    );
  }
}
