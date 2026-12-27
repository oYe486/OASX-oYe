import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:oasx/modules/home/widgets/emulator_monitor.dart';
import 'package:oasx/modules/home/widgets/log_center_panel.dart';
import 'package:oasx/modules/settings/controllers/settings_controller.dart';

/// Keeps the log/video subtree connected while another workbench tab is shown.
class RetainedLogContent extends StatelessWidget {
  const RetainedLogContent({
    super.key,
    required this.showLog,
    required this.log,
    required this.content,
  });
  final bool showLog;
  final Widget log;
  final Widget content;

  @override
  Widget build(BuildContext context) =>
      IndexedStack(index: showLog ? 0 : 1, children: [log, content]);
}

/// Shares the log pane's width and reserves space below it for video.
class LogMonitorPanel extends StatefulWidget {
  const LogMonitorPanel({super.key, required this.scriptName});

  final String scriptName;

  @override
  State<LogMonitorPanel> createState() => _LogMonitorPanelState();
}

class _LogMonitorPanelState extends State<LogMonitorPanel> {
  double _aspectRatio = 16 / 9;

  void _updateAspectRatio(double ratio) {
    if (mounted && ratio != _aspectRatio) setState(() => _aspectRatio = ratio);
  }

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<SettingsController>()) {
      return LogMonitorLayout(
        log: LogCenterPanel(scriptName: widget.scriptName),
      );
    }
    final settings = Get.find<SettingsController>();
    return Obx(() {
      final enabled = settings.enableEmulatorMonitor.value;
      return LogMonitorLayout(
        log: LogCenterPanel(scriptName: widget.scriptName),
        aspectRatio: _aspectRatio,
        monitor: enabled
            ? EmulatorMonitor(onAspectRatioChanged: _updateAspectRatio)
            : null,
      );
    });
  }
}

/// Keeps the log mounted when toggling video so its viewport is preserved.
class LogMonitorLayout extends StatelessWidget {
  const LogMonitorLayout({
    super.key,
    required this.log,
    this.monitor,
    this.aspectRatio = 16 / 9,
  });

  final Widget log;
  final Widget? monitor;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final ratio = aspectRatio.isFinite && aspectRatio > 0
            ? aspectRatio
            : 16 / 9;
        final height = constraints.maxWidth / ratio;
        final contentHeight = monitor == null
            ? constraints.maxHeight
            : math.max(constraints.maxHeight, height + 12 + 120);
        return SingleChildScrollView(
          physics: contentHeight > constraints.maxHeight
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          child: SizedBox(
            height: contentHeight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: log),
                if (monitor != null) ...[
                  const SizedBox(height: 12),
                  SizedBox(height: height, child: monitor),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
