part of 'api_client.dart';

class SchedulePlan {
  const SchedulePlan({this.nextRun, required this.reason});

  final String? nextRun;
  final String reason;
}

extension ApiClientScriptX on ApiClient {
  Future<ApiResult<SchedulePlan>> applySchedule(
    String scriptName,
    String taskName, {
    required Map<String, dynamic> changes,
    required bool recalculate,
  }) async {
    const fallback = '调度设置保存失败';
    try {
      final response = await NetOptions.instance.dio.post<dynamic>(
        '/$scriptName/$taskName/schedule/apply',
        data: {'changes': changes, 'recalculate': recalculate},
        options: _configNoCacheOptions().copyWith(
          contentType: Headers.jsonContentType,
          receiveTimeout: const Duration(seconds: 10),
        ),
      );
      final status = _responseStatusCode(response.data, response.statusCode);
      final result = _asJsonMap(_responsePayload(response.data));
      if (status != 200 || result['saved'] != true) {
        return ApiResult.failure(
          _configTransferErrorMessage(result, fallback),
          status,
        );
      }
      if (result['reason'] is! String) {
        return ApiResult.failure(fallback);
      }
      return ApiResult.success(
        SchedulePlan(
          nextRun: result['next_run'] as String?,
          reason: result['reason'],
        ),
      );
    } on DioException {
      return ApiResult.failure('$fallback，请检查后端连接');
    } on TypeError {
      return ApiResult.failure(fallback);
    }
  }

  Future<bool> runScriptTaskNow(
    String scriptName,
    String taskName, {
    String actionSource = 'api',
  }) async {
    final trace = ScheduleActionTrace.begin(
      action: 'run_now',
      source: actionSource,
      script: scriptName,
      task: taskName,
    );
    final res = await request(
      () =>
          post('/$scriptName/$taskName/run_now', queryParameters: trace.query),
    );
    final success = res.isSuccess && res.data == true;
    trace.record('response', success: success);
    return success;
  }

  /// Loads the full argument model for one task.
  Future<Map<String, dynamic>> getScriptTask(
    String scriptName,
    String taskName,
  ) async {
    final res = await request(() => get('/$scriptName/$taskName/args'));
    return res.data ?? {};
  }

  /// Persists one task argument through the generic value endpoint.
  Future<bool> putScriptArg(
    String scriptName,
    String taskName,
    String groupName,
    String argumentName,
    String type,
    dynamic value,
  ) async {
    final res = await request(
      () => put(
        '/$scriptName/$taskName/$groupName/$argumentName/value',
        queryParameters: {
          'types': type,
          'value': type == 'meta_demon_bosses' ? jsonEncode(value) : value,
        },
      ),
    );
    return res.isSuccess && res.data == true;
  }

  /// Synchronizes one task back into the waiting queue immediately.
  Future<bool> syncScriptTaskNextRun(
    String scriptName,
    String taskName,
    String targetDt, {
    String actionSource = 'api',
  }) async {
    final trace = ScheduleActionTrace.begin(
      action: 'wait_now',
      source: actionSource,
      script: scriptName,
      task: taskName,
    );
    final res = await request(
      () => put(
        '/$scriptName/$taskName/sync_next_run',
        queryParameters: {'target_dt': targetDt, ...trace.query},
      ),
    );
    final success = res.isSuccess && res.data == true;
    trace.record('response', success: success);
    return success;
  }
}
