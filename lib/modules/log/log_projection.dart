import 'package:oasx/modules/log/log_browser_models.dart';

enum LogMode {
  compact('精简'),
  standard('标准'),
  diagnostic('诊断');

  const LogMode(this.label);
  final String label;
}

enum LogTopic {
  all('全部'),
  task('任务'),
  battle('战斗'),
  navigation('导航'),
  operation('操作'),
  warning('警告'),
  error('错误');

  const LogTopic(this.label);
  final String label;
}

class LogFilter {
  const LogFilter({
    this.topic = LogTopic.all,
    this.query = '',
    this.task = '',
    this.start = '',
    this.end = '',
    this.fold = true,
    this.hideActions = false,
  });

  final LogTopic topic;
  final String query, task, start, end;
  final bool fold, hideActions;
  static const current = '@current';
  bool includesTime(String clock) {
    if (start.isEmpty && end.isEmpty) return true;
    if (clock.isEmpty) return false;
    final minute = clock.substring(0, 5);
    final afterStart = minute.compareTo(start) >= 0;
    final beforeEnd = end.isEmpty || minute.compareTo(end) <= 0;
    if (end.isNotEmpty && start.compareTo(end) > 0) {
      return afterStart || beforeEnd;
    }
    return afterStart && beforeEnd;
  }

  bool get active =>
      topic != LogTopic.all ||
      query.isNotEmpty ||
      task.isNotEmpty ||
      start.isNotEmpty ||
      end.isNotEmpty ||
      hideActions ||
      !fold;
}

class LogRow {
  LogRow(this.line, this.label);
  final ScriptLogLine line;
  String label;
  final extra = <LogRow>[];
  String get key => line.key;
}

class LogProjection {
  static final _entry = RegExp(
    r'^(?:((?:\d{4}-)?\d\d-\d\d) )?(\d\d:\d\d:\d\d)(?:\.\d+)?\s*\|\s*(DEBUG|INFO|WARNING|ERROR|CRITICAL)\s*\|\s*(.*)$',
  );
  static final _action = RegExp(
    r'^\[(?:点击|长按|滑动|拖动|点击耗时)\]|^\[[\d.]+s\] (?:Click|Swipe|Drag) ',
  );
  static final _nav = RegExp(
    r'^\[(?:路径|导航|页面切换|导航重试|当前页面|UI前往页面)\]|^(?:✅\s*\[[\d.]+s\]\s*|已)?到达页面|^庭院交叉定位',
  );
  static final _task = RegExp(r'^\[(?:调度|计划|手动|让位|恢复|空闲|闲时|协作|任务|日常|作息|启动)\]');
  static final _combat = RegExp(r'战斗|结算|胜利|挑战|斗技|本场失败|已胜|通用战斗汇总|\[组队\]|\[邀请\]');
  static final _submit = RegExp(
    r'购买|兑换|邀请|挑战|提交|抽奖|碎符|寄养|召唤|装配|换魂|点击|领取|扣款|扣除|消耗|支付|出售|进攻|建房|发起|重试|补点|上阵|刷新',
  );
  static final _wait = RegExp(
    r'^(?:\[[^\]]+\]\s*)?(?:等待|正在等待|当前位于|暂无后续计划|房间人数待确认|匹配中|正在集结|未检测到|未识别到|观战中)',
  );
  static final _decoration = RegExp(r'^[─═]{3,}');
  static final _summary = RegExp(
    r'完成|跳过|结束|上限|失败|重试|超时|开始|进度|收益|已确认|已达到|剩余|统计|已选|已进入|回执|到达页面|已到达|胜利|成功|异常|错误|未确认|已恢复|耗尽|用完|不足|放弃|未找到|中止|取消|无效|越界|停止|已满|无法|无可|延后|中断|丢弃|汇总',
  );
  static final _actionFailure = RegExp(r'超时|失败|异常|错误|未确认|中止|取消|无效');
  static final _shortAction = RegExp(
    r'^\[[\d.]+s\] (Click|Swipe|Drag) .*? @ (.+)$',
  );

  final rows = <LogRow>[];
  final copyLines = <String>[];
  final tasks = <String>{};

  LogProjection(
    Iterable<ScriptLogLine> lines,
    LogMode mode,
    LogFilter filter,
    Set<String> expanded, {
    String activeTask = '',
    DateTime? today,
  }) {
    final now = today ?? DateTime.now();
    final date = now.toIso8601String().substring(0, 10);
    final keyword = filter.query.trim().toLowerCase();
    final task = filter.task == LogFilter.current ? activeTask : filter.task;
    final compact =
        mode == LogMode.compact &&
        filter.topic == LogTopic.all &&
        keyword.isEmpty;
    LogRow? last;
    String? previous;
    for (final line in lines) {
      if (line.task.isNotEmpty) tasks.add(line.task);
      final entry = _entry.firstMatch(line.text);
      final clock = entry?[2] ?? line.continuedTime;
      final level = entry?[3] ?? line.continuedLevel;
      final body = (entry?[4] ?? line.text).trimRight();
      final action = _action.hasMatch(body);
      final outcome = _summary.hasMatch(body);
      final failedAction = action && _actionFailure.hasMatch(body);
      final important =
          level == 'WARNING' ||
          level == 'ERROR' ||
          level == 'CRITICAL' ||
          failedAction;
      final taskEvent = _task.hasMatch(body);
      final eligible = switch (filter.topic) {
        LogTopic.all => true,
        LogTopic.task => taskEvent,
        LogTopic.battle => _combat.hasMatch(body),
        LogTopic.navigation => _nav.hasMatch(body),
        LogTopic.operation => action || _submit.hasMatch(body),
        LogTopic.warning => level == 'WARNING',
        LogTopic.error => level == 'ERROR' || level == 'CRITICAL',
      };
      final matchesTask =
          filter.task.isEmpty || task.isNotEmpty && line.task == task;
      final matchesText =
          keyword.isEmpty ||
          line.text.toLowerCase().contains(keyword) ||
          mode == LogMode.diagnostic &&
              line.detail.toLowerCase().contains(keyword);
      final visibleInMode =
          !compact ||
          !action &&
              !_decoration.hasMatch(body) &&
              level != 'DEBUG' &&
              (taskEvent ||
                  outcome ||
                  _combat.hasMatch(body) ||
                  _submit.hasMatch(body));
      final hidden =
          !important && (filter.hideActions && action || !visibleInMode);
      if (!eligible ||
          !filter.includesTime(clock) ||
          !matchesTask ||
          !matchesText ||
          hidden) {
        // A filtered line is still a boundary between separate waits.
        last = null;
        previous = null;
        continue;
      }
      var label = line.text;
      if (mode == LogMode.diagnostic && line.detail.isNotEmpty) {
        label = line.detail;
      } else if (mode != LogMode.diagnostic && entry != null) {
        final sameDay =
            line.fileName.startsWith(date) &&
            (entry[1] == date || entry[1] == date.substring(5));
        final prefix = sameDay || entry[1] == null ? '' : '${entry[1]} ';
        final raw = _shortAction.firstMatch(body);
        final message = raw == null
            ? body
            : '[${const {'Click': '点击', 'Swipe': '滑动', 'Drag': '拖动'}[raw[1]]}] ${raw[2]}';
        label = '$prefix$clock | $level | $message';
      }
      copyLines.add(
        mode == LogMode.diagnostic && line.detail.isNotEmpty
            ? line.detail
            : line.text,
      );
      final canFold =
          mode != LogMode.diagnostic &&
          filter.fold &&
          !line.lineTruncated &&
          entry != null &&
          level == 'INFO' &&
          !outcome &&
          (_wait.hasMatch(body) || body.startsWith('[空闲] 下次计划 ')) &&
          !action &&
          !_submit.hasMatch(body);
      final group = canFold
          ? '${line.fileName}|${entry[1]}|${line.task}|$level|$body'
          : null;
      final row = LogRow(line, label);
      if (group != null && group == previous && last != null) {
        last.extra.add(row);
        if (expanded.contains(last.key)) {
          last.label = last.line.text;
          row.label = line.text;
          rows.add(row);
        }
      } else {
        rows.add(row);
        last = row;
      }
      previous = group;
    }
  }
}
