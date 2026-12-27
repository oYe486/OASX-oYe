part of 'log_center_panel.dart';

/// Info log list with history prefetch.
class LogCenterInfoView extends StatelessWidget {
  /// Creates the info log view.
  const LogCenterInfoView({
    super.key,
    required this.controller,
    required this.scrollController,
    required this.horizontalScrollController,
    required this.onScrollNotification,
  });

  /// Log browser controller.
  final ScriptLogBrowserController controller;

  /// Scroll controller owned by panel state.
  final ScrollController scrollController;

  /// Horizontal scroll controller used when wrapping is disabled.
  final ScrollController horizontalScrollController;

  /// Scroll notification handler.
  final bool Function(ScrollNotification notification) onScrollNotification;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      controller.visibleRows = const [];
      if (controller.infoLoading.value && controller.lines.isEmpty) {
        return const Center(child: CircularProgressIndicator());
      }
      if (controller.infoError.value.isNotEmpty && controller.lines.isEmpty) {
        return _buildMessage(context, controller.infoError.value);
      }
      if (controller.lines.isEmpty) {
        return _buildMessage(context, I18n.homeNoLog.tr);
      }
      final projection = controller.projection;
      final rows = projection.rows;
      controller.visibleRows = rows;
      final wrap = controller.wrapLines.value;
      final loading = controller.olderLoading.value;
      final active = controller.filter.value.active;
      final canLoadOlder =
          !controller.reachedStart &&
          (controller.olderCursor?.isNotEmpty ?? false);
      final following = controller.autoScroll.value;
      return LayoutBuilder(
        builder: (context, box) {
          final showSummary = box.maxHeight > 115;
          return Column(
            children: [
              if (showSummary)
                _LogSummary(
                  controller,
                  projection,
                  following: following,
                  loadOlder: canLoadOlder && rows.isNotEmpty && !loading
                      ? _older
                      : null,
                ),
              if (loading) const LinearProgressIndicator(minHeight: 2),
              Expanded(
                child: rows.isEmpty
                    ? SingleChildScrollView(
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                controller.filter.value.task ==
                                            LogFilter.current &&
                                        controller.liveTask.isEmpty
                                    ? '当前没有已确认的执行任务'
                                    : '已加载的日志中没有匹配项',
                              ),
                              if (active)
                                TextButton(
                                  onPressed: () => controller.applyFilter(
                                    const LogFilter(),
                                    controller.mode.value,
                                  ),
                                  child: const Text('清除筛选'),
                                ),
                              if (canLoadOlder)
                                TextButton(
                                  onPressed: loading ? null : _older,
                                  child: const Text('查看更早的日志'),
                                ),
                            ],
                          ),
                        ),
                      )
                    : _buildList(context, wrap, rows),
              ),
            ],
          );
        },
      );
    });
  }

  void _older() {
    if (controller.autoScroll.value) controller.toggleAutoScroll();
    controller.syncWindowLimitForMode();
    controller.prefetchOlder();
  }

  Widget _buildList(BuildContext context, bool wrapLines, List<LogRow> rows) {
    return Scrollbar(
      controller: scrollController,
      interactive: true,
      thumbVisibility: true,
      notificationPredicate: (notification) {
        return notification.metrics.axis == Axis.vertical;
      },
      child: ScrollConfiguration(
        behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
        child: ClipRect(child: _buildScrollableArea(context, wrapLines, rows)),
      ),
    );
  }

  Widget _buildScrollableArea(
    BuildContext context,
    bool wrapLines,
    List<LogRow> rows,
  ) {
    if (wrapLines) {
      return _buildVerticalList(context, rows, wrapLines: true);
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = _resolveContentWidth(context, constraints.maxWidth);
        return Scrollbar(
          controller: horizontalScrollController,
          interactive: true,
          thumbVisibility: width > constraints.maxWidth,
          notificationPredicate: (notification) {
            return notification.metrics.axis == Axis.horizontal;
          },
          child: SingleChildScrollView(
            controller: horizontalScrollController,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: _buildVerticalList(context, rows, wrapLines: false),
            ),
          ),
        );
      },
    );
  }

  Widget _buildVerticalList(
    BuildContext context,
    List<LogRow> rows, {
    required bool wrapLines,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () => _openCopyDialog(context),
      child: NotificationListener<ScrollNotification>(
        onNotification: onScrollNotification,
        child: ListView.builder(
          key: ValueKey<String>('log-info-${controller.scriptName}'),
          controller: scrollController,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            final text = LogCenterLogText(
              line: row.label,
              maxLines: wrapLines ? null : 1,
              overflow: wrapLines ? TextOverflow.clip : TextOverflow.visible,
              softWrap: wrapLines,
            );
            if (row.extra.isEmpty) return text;
            final open = controller.expandedRows.contains(row.key);
            return Row(
              children: [
                Expanded(child: text),
                Tooltip(
                  message: open ? '收起等待记录' : '展开全部时间记录',
                  child: InkWell(
                    onTap: () => controller.toggleFold(row.key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Text(
                        open ? '收起' : '×${row.extra.length + 1}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  double _resolveContentWidth(BuildContext context, double viewportWidth) {
    final fontSize = Theme.of(context).textTheme.bodyMedium?.fontSize ?? 14;
    final longest = controller.mode.value == LogMode.diagnostic
        ? controller.lines.fold<int>(0, (width, line) {
            final n = (line.detail.isEmpty ? line.text : line.detail).runes
                .fold<int>(0, (n, c) => n + (c > 255 ? 2 : 1));
            return n > width ? n : width;
          })
        : controller.maxLineWidthScore;
    final estimatedWidth =
        longest * MediaQuery.textScalerOf(context).scale(fontSize) * 0.72 + 90;
    return estimatedWidth < viewportWidth ? viewportWidth : estimatedWidth;
  }

  Widget _buildMessage(BuildContext context, String message) {
    return Center(
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }

  /// Opens the dedicated copy dialog with the current info log body.
  void _openCopyDialog(BuildContext context) {
    showLogCenterCopyDialog(
      context,
      text: controller.infoLogText,
      onCopy: controller.copyText,
    );
  }
}
