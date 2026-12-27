import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';

@immutable
class LiveClick {
  const LiveClick(
    this.time,
    this.source,
    this.point,
    this.bounds,
    this.label,
    this.match,
  );
  final Rect? match;
  final int time;
  final Size source;
  final Offset point;
  final List<Offset> bounds;
  final String label;

  static LiveClick? parse(Uint8List bytes) {
    try {
      final data = jsonDecode(utf8.decode(bytes));
      if (data is! Map<String, dynamic>) return null;
      final size = Size(
        (data['w'] as num).toDouble(),
        (data['h'] as num).toDouble(),
      );
      final point = Offset(
        (data['x'] as num).toDouble(),
        (data['y'] as num).toDouble(),
      );
      if (!size.isFinite || !size.contains(point) || size.longestSide > 16384) {
        return null;
      }
      final bounds = <Offset>[];
      if (data['rect'] case [num x, num y, num w, num h]) {
        final r = Rect.fromLTWH(
          x.toDouble(),
          y.toDouble(),
          w.toDouble(),
          h.toDouble(),
        );
        if (!r.isEmpty && r.isFinite) {
          bounds.addAll([r.topLeft, r.topRight, r.bottomRight, r.bottomLeft]);
        }
      } else if (data['polygon'] case final List vertices) {
        if (vertices.length < 3 || vertices.length > 80) return null;
        for (final p in vertices) {
          if (p case [num x, num y]) {
            bounds.add(Offset(x.toDouble(), y.toDouble()));
          } else {
            return null;
          }
        }
      }
      if (bounds.any((v) => !v.isFinite || v.distance > 65536)) return null;
      Rect? match;
      if (data['match'] case [num x, num y, num w, num h]) {
        final r = Rect.fromLTWH(
          x.toDouble(),
          y.toDouble(),
          w.toDouble(),
          h.toDouble(),
        );
        if (r.isFinite && !r.isEmpty && (Offset.zero & size).overlaps(r)) {
          match = r;
        }
      }
      return LiveClick(
        data['ms'] as int,
        size,
        point,
        bounds,
        data['label'] as String,
        match,
      );
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  String get caption => '落点 (${point.dx.round()}, ${point.dy.round()})';
}

class ClickPainter extends CustomPainter {
  const ClickPainter(
    this.events, {
    required this.range,
    required this.dots,
    this.showMatch = false,
  });
  final bool showMatch;
  final List<LiveClick> events;
  final bool range, dots;
  @override
  void paint(Canvas canvas, Size size) {
    if (events.isEmpty || size.isEmpty) return;
    canvas.clipRect(Offset.zero & size);
    final last = events.last;
    for (final e in events) {
      if ((size.aspectRatio / e.source.aspectRatio - 1).abs() > .02) continue;
      Offset transform(Offset p) => Offset(
        p.dx * size.width / e.source.width,
        p.dy * size.height / e.source.height,
      );
      final match = e.match;
      if (showMatch && identical(e, last) && match != null) {
        canvas.drawRect(
          Rect.fromPoints(
            transform(match.topLeft),
            transform(match.bottomRight),
          ),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2
            ..color = const Color(0xffffd642),
        );
      }
      if (range && identical(e, last) && e.bounds.isNotEmpty) {
        final path = Path()..addPolygon(e.bounds.map(transform).toList(), true);
        canvas.drawPath(path, Paint()..color = const Color(0x2825e4ff));
        final outline = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = const Color(0xff32ecff);
        for (final edge in path.computeMetrics()) {
          for (double d = 0; d < edge.length; d += 9) {
            canvas.drawPath(edge.extractPath(d, d + 5), outline);
          }
        }
      }
      if (dots) {
        final center = transform(e.point);
        final scale = identical(last, e) ? 1.0 : .65;
        for (final (radius, color) in const [
          (13, 0x55ef284d),
          (10, 0xffffffff),
          (8, 0xffff3953),
          (5, 0xffffffff),
          (3, 0xffff3953),
        ]) {
          canvas.drawCircle(
            center,
            radius * scale,
            Paint()..color = Color(color),
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(ClickPainter old) =>
      old.events != events ||
      old.range != range ||
      old.dots != dots ||
      old.showMatch != showMatch;
}

class AnnotatedVideo extends StatefulWidget {
  const AnnotatedVideo({
    super.key,
    required this.bytes,
    required this.aspect,
    required this.events,
    required this.range,
    required this.dots,
    required this.coords,
    this.showMatch = false,
    this.source,
    this.received,
  });
  final Uint8List bytes;
  final double aspect;
  final List<LiveClick> events;
  final bool range, dots, coords, showMatch;
  final Size? source;
  final DateTime? received;
  @override
  State<AnnotatedVideo> createState() => _AnnotatedVideoState();
}

class _AnnotatedVideoState extends State<AnnotatedVideo> {
  Offset? pointer;
  @override
  Widget build(BuildContext context) {
    final latest = widget.events.lastOrNull;
    return Center(
      child: AspectRatio(
        aspectRatio: widget.aspect,
        child: LayoutBuilder(
          builder: (context, box) {
            final source = latest?.source ?? widget.source;
            final hover = pointer;
            final caption = widget.coords && hover != null && source != null
                ? '指针 (${(hover.dx * source.width / box.maxWidth).floor()}, ${(hover.dy * source.height / box.maxHeight).floor()})'
                : latest != null && widget.dots && widget.coords
                ? latest.caption
                : '';
            return MouseRegion(
              onHover: widget.coords
                  ? (e) => setState(() => pointer = e.localPosition)
                  : null,
              onExit: (_) => setState(() => pointer = null),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(
                    widget.bytes,
                    fit: BoxFit.contain,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const Center(
                      child: Text(
                        '画面解码失败',
                        style: TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                  CustomPaint(
                    painter: ClickPainter(
                      widget.events,
                      range: widget.range,
                      dots: widget.dots,
                      showMatch: widget.showMatch,
                    ),
                  ),
                  if (widget.received != null &&
                      box.maxHeight > 120 &&
                      box.maxWidth > 280) ...[
                    Positioned(
                      left: 9,
                      top: 9,
                      child: _badge(
                        '实时画面   ${widget.received.toString().substring(11, 19)}',
                      ),
                    ),
                    if (source != null)
                      Positioned(
                        right: 9,
                        top: 9,
                        child: _badge(
                          '${source.width.toInt()} × ${source.height.toInt()}',
                        ),
                      ),
                  ],
                  if (caption.isNotEmpty && box.maxHeight > 70)
                    Positioned(
                      left: 8,
                      bottom: 7,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xbb141a2a),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          child: Text(
                            caption,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

Widget _badge(String label) => DecoratedBox(
  decoration: BoxDecoration(
    color: const Color(0xb5182035),
    borderRadius: BorderRadius.circular(22),
  ),
  child: Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
    child: Text(
      label,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  ),
);
