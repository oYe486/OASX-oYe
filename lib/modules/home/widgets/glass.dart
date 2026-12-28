import 'package:oasx/config/theme.dart' show headingStyle, Appearance;
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';

const ink = Color(0xff1a2030);
const mint = Color(0xff058865);
bool night(BuildContext c) => Theme.of(c).brightness == Brightness.dark;
Color muted(BuildContext c) =>
    night(c) ? const Color(0xffb9c8e7) : const Color(0xff4d5f7c);
Color accent(BuildContext c) => Theme.of(c).colorScheme.primary;

class GlassBackground extends StatelessWidget {
  const GlassBackground({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final dark = night(context);
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: Appearance.of(context).background(dark),
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(.83, -1),
            radius: 1.13,
            colors: [
              dark
                  ? Appearance.of(
                      context,
                    ).tint(const Color(0x44396db0), .22).withValues(alpha: .27)
                  : const Color(0xfff8faf5),
              dark ? const Color(0x00396db0) : const Color(0x00f8faf5),
            ],
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: DefaultTextStyle(
            style: Theme.of(
              context,
            ).textTheme.bodyMedium!.copyWith(color: scheme.onSurface),
            child: child,
          ),
        ),
      ),
    );
  }
}

class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = 21,
    this.solid = false,
    this.flat = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double radius;
  final bool solid, flat;
  @override
  Widget build(BuildContext context) {
    final dark = night(context);
    final c = dark
        ? Appearance.of(context).tint(const Color(0xff344264), .22)
        : Colors.white;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            c.withValues(alpha: solid ? 0.82 : .49),
            c.withValues(alpha: solid ? 0.57 : .30),
          ],
        ),
        border: Border.all(
          width: 1.25,
          color: Colors.white.withValues(alpha: dark ? 0.16 : .63),
        ),
        borderRadius: BorderRadius.circular(radius),
        boxShadow: flat
            ? null
            : [
                BoxShadow(
                  color: const Color(
                    0xff273960,
                  ).withValues(alpha: dark ? 0.32 : .15),
                  blurRadius: 22,
                  offset: const Offset(1, 11),
                ),
              ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(1.2),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: BorderRadius.circular(radius - 1),
          clipBehavior: Clip.antiAlias,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class GIcon extends StatelessWidget {
  const GIcon(
    this.icon,
    this.tip,
    this.tap, {
    super.key,
    this.size = 30,
    this.color,
  });
  final IconData icon;
  final String tip;
  final VoidCallback? tap;
  final double size;
  final Color? color;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tip,
    onPressed: tap,
    style: IconButton.styleFrom(
      minimumSize: Size.square(size),
      fixedSize: Size.square(size),
      padding: EdgeInsets.zero,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
    icon: Icon(icon, size: 18),
    color: color ?? muted(context),
  );
}

Widget capsule(
  BuildContext context,
  String text,
  IconData icon,
  VoidCallback? onTap, {
  bool primary = false,
  double height = 38,
}) {
  final color = primary
      ? Colors.white
      : Theme.of(context).colorScheme.onSurface;
  return Opacity(
    opacity: onTap == null ? 0.55 : 1,
    child: DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: primary
              ? [
                  Appearance.of(context).tint(const Color(0xff7182ed), .86),
                  Appearance.of(context).tint(const Color(0xff495bc3), 1),
                ]
              : night(context)
              ? [
                  Appearance.of(context).tint(const Color(0xff39496f), .22),
                  Appearance.of(context).tint(const Color(0xff273652), .22),
                ]
              : const [Color(0xdeffffff), Color(0x95ffffff)],
        ),
        boxShadow: [
          BoxShadow(
            color: primary
                ? Appearance.of(context).seed.withValues(alpha: .3)
                : const Color(0x17223365),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(32),
          onTap: onTap,
          child: Container(
            height: height,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: color, size: 17),
                if (text.isNotEmpty) ...[
                  const SizedBox(width: 6),
                  Text(
                    text,
                    style: TextStyle(
                      color: color,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget titleText(String title) => Text(
  title,
  maxLines: 1,
  overflow: TextOverflow.ellipsis,
  style: headingStyle.copyWith(fontSize: 25, letterSpacing: 3, height: 1.4),
);
Widget dot(bool on) => Container(
  width: 8,
  height: 8,
  decoration: BoxDecoration(
    shape: BoxShape.circle,
    color: on ? mint : Colors.blueGrey,
    boxShadow: on
        ? const [BoxShadow(color: Color(0x66039075), blurRadius: 6)]
        : null,
  ),
);

Widget segments(
  BuildContext c,
  List<String> labels,
  int value,
  ValueChanged<int> choose,
) => Glass(
  flat: true,
  radius: 22,
  padding: const EdgeInsets.all(3),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final (i, label) in labels.indexed)
        InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () => choose(i),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: i == value ? ink : null,
              borderRadius: BorderRadius.circular(22),
              boxShadow: i == value
                  ? const [
                      BoxShadow(
                        color: Color(0x440f1d44),
                        blurRadius: 8,
                        offset: Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (labels.length == 2 && labels.first == '上下') ...[
                  Icon(
                    i == 0
                        ? Icons.splitscreen_rounded
                        : Icons.vertical_split_rounded,
                    size: 14,
                    color: i == value ? Colors.white : muted(c),
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: i == value ? Colors.white : muted(c),
                  ),
                ),
              ],
            ),
          ),
        ),
    ],
  ),
);

class DeskSplit extends StatefulWidget {
  const DeskSplit({
    super.key,
    required this.id,
    required this.first,
    required this.second,
    this.axis = Axis.horizontal,
    required this.initial,
    required this.minFirst,
    required this.minSecond,
    this.maxFirst = double.infinity,
    this.reset = 0,
  });
  final String id;
  final Widget first, second;
  final Axis axis;
  final double initial, minFirst, minSecond, maxFirst;
  final int reset;
  @override
  State<DeskSplit> createState() => _SplitState();
}

class _SplitState extends State<DeskSplit> {
  String get key => 'v32.layout.${widget.id}';
  double? ratio;
  double? origin;
  bool hover = false;
  @override
  void initState() {
    super.initState();
    load();
  }

  void load() {
    ratio = GetStorage().read<double>(key);
  }

  @override
  void didUpdateWidget(DeskSplit oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.id != oldWidget.id || widget.reset != oldWidget.reset) load();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, b) {
      final x = widget.axis == Axis.horizontal;
      final available = math.max(0.0, (x ? b.maxWidth : b.maxHeight) - 18);
      final high = math.max(
        0.0,
        math.min(available - widget.minSecond, widget.maxFirst),
      );
      final low = math.min(high, widget.minFirst);
      final extent = ((ratio ?? widget.initial) * available).clamp(low, high);
      void move(double amount) {
        if (available <= 0) return;
        setState(() => ratio = (extent + amount).clamp(low, high) / available);
      }

      void save() {
        if (ratio != null) GetStorage().write(key, ratio);
      }

      return Flex(
        direction: widget.axis,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: x ? extent : null,
            height: x ? null : extent,
            child: widget.first,
          ),
          MouseRegion(
            cursor: x
                ? SystemMouseCursors.resizeColumn
                : SystemMouseCursors.resizeRow,
            onEnter: (_) => setState(() => hover = true),
            onExit: (_) => setState(() => hover = false),
            child: Semantics(
              label: '调整区域大小',
              onIncrease: () {
                move(16);
                save();
              },
              onDecrease: () {
                move(-16);
                save();
              },
              child: GestureDetector(
                key: ValueKey(key),
                behavior: HitTestBehavior.opaque,
                onDoubleTap: () {
                  setState(() => ratio = null);
                  GetStorage().remove(key);
                },
                onPanStart: (e) => origin =
                    (x ? e.globalPosition.dx : e.globalPosition.dy) - extent,
                onPanEnd: (_) => save(),
                onPanCancel: save,
                onPanUpdate: (e) => move(
                  (x ? e.globalPosition.dx : e.globalPosition.dy) -
                      (origin ?? 0) -
                      extent,
                ),
                child: SizedBox(
                  width: x ? 18 : null,
                  height: x ? null : 18,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: x ? 1 : double.infinity,
                        height: x ? double.infinity : 1,
                        color: muted(context).withValues(alpha: .18),
                      ),
                      Container(
                        width: x ? 7 : 44,
                        height: x ? 44 : 7,
                        decoration: BoxDecoration(
                          color: hover
                              ? accent(context)
                              : muted(context).withValues(alpha: .55),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.white70),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: widget.second),
        ],
      );
    },
  );
}

IconData taskIcon(String name) {
  final t = name;
  if (t.contains('设备')) return Icons.devices_rounded;
  if (t.contains('截图')) return Icons.center_focus_strong_rounded;
  if (t.contains('调度')) return Icons.schedule_rounded;
  if (t.contains('通知')) return Icons.notifications_rounded;
  if (t.contains('装饰')) return Icons.palette_rounded;
  if (t.contains('探索')) return Icons.explore_rounded;
  if (t.contains('商店')) return Icons.storefront_rounded;
  if (t.contains('结界')) return Icons.hexagon_rounded;
  if (t.contains('斗技')) return Icons.emoji_events_rounded;
  if (t.contains('御魂') || t.contains('大蛇')) return Icons.bolt_rounded;
  if (t.contains('战') || t.contains('突破')) return Icons.shield_rounded;
  if (t.contains('猫') || t.contains('宠物')) return Icons.pets_rounded;
  if (t.contains('委派')) return Icons.mail_rounded;
  if (t.contains('夜') || t.contains('魔')) return Icons.dark_mode_rounded;
  if (t.contains('悬赏')) return Icons.sell_rounded;
  if (t.contains('鬼')) return Icons.terrain_rounded;
  if (t.contains('闲')) return Icons.grid_view_rounded;
  return Icons.redeem_rounded;
}

/// Shared second-level navigation for task and system settings.
class GlassMenuItem extends StatelessWidget {
  const GlassMenuItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.count,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final int? count;
  @override
  Widget build(BuildContext context) {
    final fg = selected
        ? Theme.of(context).colorScheme.onSurface
        : muted(context);
    final radius = BorderRadius.circular(15);
    return Semantics(
      button: true,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          decoration: BoxDecoration(
            color: selected
                ? (night(context)
                      ? Appearance.of(
                          context,
                        ).tint(const Color(0xff45567b), .22)
                      : const Color(0xd9ffffff))
                : Colors.transparent,
            borderRadius: radius,
            boxShadow: selected
                ? const [
                    BoxShadow(
                      color: Color(0x182d4075),
                      blurRadius: 9,
                      offset: Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onTap,
              borderRadius: radius,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 150),
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: selected ? ink : fg.withValues(alpha: .08),
                      ),
                      child: Icon(
                        icon,
                        size: 16,
                        color: selected ? Colors.white : fg,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: fg,
                          fontSize: 13,
                          fontWeight: selected
                              ? FontWeight.bold
                              : FontWeight.w500,
                        ),
                      ),
                    ),
                    const SizedBox(width: 3),
                    if (count != null)
                      Container(
                        alignment: Alignment.center,
                        constraints: const BoxConstraints(minWidth: 23),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: (selected ? accent(context) : fg).withValues(
                            alpha: .09,
                          ),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: selected ? accent(context) : fg,
                          ),
                        ),
                      )
                    else if (selected)
                      Icon(Icons.chevron_right_rounded, size: 16, color: fg),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

PopupMenuItem<T> glassAction<T>(
  T value,
  String label,
  IconData icon, {
  bool selected = false,
}) => PopupMenuItem<T>(
  value: value,
  height: 41,
  child: Builder(
    builder: (c) => Semantics(
      selected: selected,
      child: Row(
        children: [
          Icon(icon, size: 17, color: selected ? accent(c) : muted(c)),
          const SizedBox(width: 11),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? accent(c) : Theme.of(c).colorScheme.onSurface,
              ),
            ),
          ),
          if (selected) Icon(Icons.check_rounded, size: 17, color: accent(c)),
        ],
      ),
    ),
  ),
);
