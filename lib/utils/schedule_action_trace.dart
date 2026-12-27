import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Correlates a local scheduling action with the backend access log.
/// Only action metadata is recorded; request bodies and settings are excluded.
class ScheduleActionTrace {
  ScheduleActionTrace._(
    this.id,
    this.action,
    this.source,
    this.script,
    this.task,
  );

  static void Function(String) write = debugPrint;
  static int _sequence = 0;
  static final _session = DateTime.now().microsecondsSinceEpoch.toRadixString(
    36,
  );

  final String id;
  final String action;
  final String source;
  final String script;
  final String? task;

  static ScheduleActionTrace begin({
    required String action,
    required String source,
    required String script,
    String? task,
  }) {
    final trace = ScheduleActionTrace._(
      '$_session-${++_sequence}',
      action,
      source,
      script,
      task,
    );
    trace.record('requested');
    return trace;
  }

  Map<String, String> get query => {'action_id': id, 'action_source': source};

  void record(String event, {bool? success}) {
    final metadata = {
      'id': id,
      'action': action,
      'source': source,
      'script': script,
      if (task != null) 'task': task,
      'event': event,
      if (success != null) 'success': success,
    };
    write('Schedule action ${jsonEncode(metadata)}');
  }
}
