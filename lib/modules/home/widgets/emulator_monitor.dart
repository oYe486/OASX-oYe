import 'dart:async';
import 'dart:typed_data';
import 'click_overlay.dart';

import 'package:flutter/material.dart';
import 'package:flutter_nb_net/flutter_net.dart' hide Response;
import 'package:get/get.dart';
import 'package:oasx/api/api_client.dart';
import 'package:oasx/service/emulator_monitor_service.dart';
import 'package:oasx/modules/home/controllers/dashboard_controller.dart';
import 'package:oasx/service/script_service.dart';
import 'package:oasx/translation/i18n_content.dart';

String? selectMonitorConfiguration(
  List<String> running,
  String active,
  String? selected,
) {
  if (running.contains(selected)) return selected;
  if (running.contains(active)) return active;
  return running.firstOrNull;
}

/// Follows a running configuration, with a chooser for simultaneous runs.
class EmulatorMonitor extends StatefulWidget {
  const EmulatorMonitor({super.key, this.onAspectRatioChanged});

  final ValueChanged<double>? onAspectRatioChanged;

  @override
  State<EmulatorMonitor> createState() => _EmulatorMonitorState();
}

class _EmulatorMonitorState extends State<EmulatorMonitor> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final scripts = Get.find<ScriptService>();
      final running = scripts.scriptModelMap.keys
          .where(scripts.isRunning)
          .toList();
      final active = Get.find<HomeDashboardController>().activeScriptName.value;
      final name = selectMonitorConfiguration(running, active, _selected);
      return Material(
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        color: Theme.of(context).colorScheme.surfaceContainerHigh,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (name == null)
              Center(child: Text(I18n.monitorIdle.tr))
            else
              EmulatorMonitorFrame(
                key: ValueKey('$name:${ApiClient().address}'),
                name: name,
                onAspectRatioChanged: widget.onAspectRatioChanged,
              ),
            if (running.length > 1)
              Positioned(
                top: 4,
                right: 4,
                child: PopupMenuButton<String>(
                  tooltip: I18n.emulatorMonitor.tr,
                  icon: const Icon(
                    Icons.swap_horiz_rounded,
                    color: Colors.white,
                  ),
                  onSelected: (value) => setState(() => _selected = value),
                  itemBuilder: (_) => running
                      .map(
                        (value) => CheckedPopupMenuItem(
                          value: value,
                          checked: value == name,
                          child: Text(value),
                        ),
                      )
                      .toList(),
                ),
              ),
          ],
        ),
      );
    });
  }
}

/// Reads image dimensions without decoding the video frame a second time.
double? monitorFrameAspectRatio(Uint8List bytes) {
  int uint16(int offset) => (bytes[offset] << 8) | bytes[offset + 1];
  if (bytes.length >= 24 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47) {
    final view = ByteData.sublistView(bytes);
    final width = view.getUint32(16);
    final height = view.getUint32(20);
    return width > 0 && height > 0 ? width / height : null;
  }
  if (bytes.length < 4 || bytes[0] != 0xff || bytes[1] != 0xd8) return null;
  var offset = 2;
  while (offset + 4 <= bytes.length) {
    if (bytes[offset] != 0xff) return null;
    if (bytes[offset + 1] == 0xff) {
      offset++;
      continue;
    }
    final marker = bytes[offset + 1];
    if (marker == 0xda || marker == 0xd9) return null;
    if (marker == 0x01 || (marker >= 0xd0 && marker <= 0xd7)) {
      offset += 2;
      continue;
    }
    final length = uint16(offset + 2);
    if (length < 2 || offset + 2 + length > bytes.length) return null;
    if (marker >= 0xc0 &&
        marker <= 0xcf &&
        marker != 0xc4 &&
        marker != 0xc8 &&
        marker != 0xcc &&
        length >= 7) {
      final height = uint16(offset + 5);
      final width = uint16(offset + 7);
      return width > 0 && height > 0 ? width / height : null;
    }
    offset += length + 2;
  }
  return null;
}

/// Decodes length-prefixed JPEG frames; zero-length packets are heartbeats.
Stream<Uint8List> decodeMonitorFrames(
  Stream<Uint8List> source, {
  ValueChanged<LiveClick>? onClick,
}) async* {
  bool event = false;
  final buffer = <int>[];
  int? expected;
  await for (final chunk in source) {
    buffer.addAll(chunk);
    Uint8List? latest;
    while (true) {
      if (expected == null) {
        if (buffer.length < 4) break;
        expected =
            (buffer[0] << 24) |
            (buffer[1] << 16) |
            (buffer[2] << 8) |
            buffer[3];
        buffer.removeRange(0, 4);
        event = (expected & 0x80000000) != 0;
        expected &= 0x7fffffff;
        if (expected > (event ? 4096 : 2 * 1024 * 1024)) {
          throw const FormatException('Invalid monitor frame size');
        }
      }
      if (buffer.length < expected) break;
      if (expected > 0) {
        final bytes = Uint8List.fromList(buffer.sublist(0, expected));
        if (event) {
          final click = LiveClick.parse(bytes);
          if (click != null) onClick?.call(click);
        } else {
          latest = bytes;
        }
        buffer.removeRange(0, expected);
      }
      expected = null;
    }
    if (latest != null) yield latest;
  }
  if (expected != null || buffer.isNotEmpty) {
    throw const FormatException('Incomplete monitor frame');
  }
}

/// Holds a continuous ADB video subscription while the viewer is visible.
class EmulatorMonitorFrame extends StatefulWidget {
  const EmulatorMonitorFrame({
    super.key,
    required this.name,
    this.loadFrames,
    this.range = false,
    this.dots = false,
    this.coords = true,
    this.trail = false,
    this.showMatch = false,
    this.paused = false,
    this.onCapture,
    this.onAspectRatioChanged,
  });

  final String name;
  final bool range, dots, coords, trail, paused, showMatch;
  final void Function(LiveClick, Uint8List, double)? onCapture;
  final Stream<Uint8List> Function()? loadFrames;
  final ValueChanged<double>? onAspectRatioChanged;

  @override
  State<EmulatorMonitorFrame> createState() => _EmulatorMonitorFrameState();
}

class _EmulatorMonitorFrameState extends State<EmulatorMonitorFrame> {
  final _dio = Dio();
  CancelToken? _cancel;
  Timer? _timer;
  Uint8List? _frame, _pendingFrame;
  Size? _source;
  DateTime? _received;
  bool _failed = false;
  double? _aspectRatio;
  int _generation = 0;
  final _events = <LiveClick>[];
  Timer? _expiry;
  void _click(LiveClick event) {
    final frame = _frame;
    if (!mounted ||
        frame == null ||
        widget.paused ||
        _aspectRatio == null ||
        (_aspectRatio! / event.source.aspectRatio - 1).abs() > .02 ||
        (DateTime.now().millisecondsSinceEpoch - event.time).abs() > 3000) {
      return;
    }
    _source = event.source;
    _events.add(event);
    if (_events.length > 3) _events.removeAt(0);
    widget.onCapture?.call(event, frame, _aspectRatio!);
    _expire();
  }

  void _expire() {
    _expiry?.cancel();
    if (!mounted || widget.paused) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    setState(() => _events.removeWhere((e) => now - e.time >= 2400));
    if (_events.isNotEmpty) {
      _expiry = Timer(const Duration(milliseconds: 200), _expire);
    }
  }

  @override
  void didUpdateWidget(EmulatorMonitorFrame oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.name != widget.name) {
      _events.clear();
      _clearFrame();
      _aspectRatio = null;
      _connect();
    } else if (oldWidget.paused && !widget.paused) {
      if (_pendingFrame != null) {
        _clearFrame();
        _received = DateTime.now();
        _frame = _pendingFrame;
        _pendingFrame = null;
        _aspectRatio = monitorFrameAspectRatio(_frame!) ?? _aspectRatio;
      }
      _expire();
    }
  }

  StreamSubscription<Uint8List>? _subscription;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Stream<Uint8List> _load(CancelToken cancel) async* {
    final options = RequestOptions(
      baseUrl: ApiClient().address,
      path: '/monitor/stream',
      queryParameters: {'name': widget.name},
      responseType: ResponseType.stream,
      connectTimeout: const Duration(seconds: 3),
      receiveTimeout: const Duration(seconds: 15),
      cancelToken: cancel,
    );
    await EmulatorMonitorService.instance.rewrite(options);
    if (!mounted || cancel.isCancelled) return;
    final response = await _dio.fetch<ResponseBody>(options);
    yield* decodeMonitorFrames(
      response.data!.stream.timeout(const Duration(seconds: 15)),
      onClick: (e) {
        if (!cancel.isCancelled) _click(e);
      },
    );
  }

  void _clearFrame() {
    final old = _frame;
    _frame = null;
    if (old != null) {
      PaintingBinding.instance.imageCache.evict(MemoryImage(old));
    }
  }

  void _disconnect() {
    _generation++;
    _timer?.cancel();
    _pendingFrame = null;
    _source = null;
    _expiry?.cancel();
    _events.clear();
    _cancel?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
  }

  void _connect() {
    _disconnect();
    if (!mounted) return;
    final generation = _generation;
    final cancel = _cancel = CancelToken();
    void failed([Object? error]) {
      if (!mounted || generation != _generation) return;
      _disconnect();
      setState(() {
        _clearFrame();
        _failed = true;
      });
      _timer = Timer(const Duration(seconds: 3), _connect);
    }

    _subscription = (widget.loadFrames?.call() ?? _load(cancel)).listen(
      (bytes) {
        if (!mounted || generation != _generation) return;
        if (widget.paused && _frame != null) {
          _pendingFrame = bytes;
          return;
        }
        if (identical(_frame, bytes)) return;
        final ratio = monitorFrameAspectRatio(bytes);
        if (ratio != null && ratio != _aspectRatio) {
          _aspectRatio = ratio;
          widget.onAspectRatioChanged?.call(ratio);
        }
        setState(() {
          _clearFrame();
          _received = DateTime.now();
          _frame = bytes;
          _failed = false;
        });
      },
      onError: failed,
      onDone: failed,
      cancelOnError: true,
    );
  }

  @override
  void dispose() {
    _disconnect();
    _clearFrame();
    _dio.close(force: true);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _frame;
    return ColoredBox(
      color: Colors.black,
      child: bytes == null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  (_failed ? I18n.monitorUnavailable : I18n.monitorLoading).tr,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            )
          : AnnotatedVideo(
              bytes: bytes,
              aspect: _aspectRatio ?? 16 / 9,
              events: widget.trail
                  ? _events.toList()
                  : _events.isEmpty
                  ? []
                  : [_events.last],
              range: widget.range,
              dots: widget.dots,
              coords: widget.coords,
              showMatch: widget.showMatch,
              source: _source,
              received: _received,
            ),
    );
  }
}
