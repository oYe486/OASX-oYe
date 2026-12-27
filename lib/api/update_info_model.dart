import 'package:flutter_nb_net/flutter_net.dart';

class UpdateInfoModel extends BaseNetModel {
  UpdateInfoModel({
    this.isUpdate = false,
    this.updateAvailable = false,
    this.branch = '',
    this.currentCommit = const [],
    this.latestCommit = const [],
    this.commit = const [],
    this.success = false,
    this.updated = false,
    this.restartRequired = false,
    this.dirty = false,
    this.ahead = 0,
    this.behind = 0,
    this.state = '',
    this.error = '',
    this.reason = '',
  });

  factory UpdateInfoModel.fromJson(dynamic json) {
    final info = UpdateInfoModel();
    if (json is! Map) {
      info.state = 'error';
      info.error = '更新服务返回了无效数据';
      return info;
    }
    info.isUpdate = json['is_update'] == true;
    info.updateAvailable = json['update_available'] == true || info.isUpdate;
    info.branch = json['branch'] is String ? json['branch'] : '';
    info.currentCommit = _commit(json['current_commit']);
    info.latestCommit = _commit(json['latest_commit']);
    info.commit = json['commit'] is List
        ? (json['commit'] as List)
              .map(_commit)
              .where((row) => row.isNotEmpty)
              .toList()
        : [];
    info.success = json['success'] == true;
    info.updated = json['updated'] == true;
    info.restartRequired = json['restart_required'] == true;
    info.dirty = json['dirty'] == true;
    info.ahead = json['ahead'] is int ? json['ahead'] : 0;
    info.behind = json['behind'] is int ? json['behind'] : 0;
    info.state = json['state'] is String ? json['state'] : '';
    info.error = json['error'] is String ? json['error'] : '';
    info.reason = json['reason'] is String ? json['reason'] : '';
    return info;
  }

  static List<String> _commit(dynamic value) =>
      value is List && value.length >= 4 && value.every((e) => e is String)
      ? value.cast<String>()
      : [];

  @override
  UpdateInfoModel fromJson(Map<String, dynamic> json) =>
      UpdateInfoModel.fromJson(json);

  bool isUpdate;
  bool updateAvailable;
  String branch;
  List<String> currentCommit;
  List<String> latestCommit;
  List<List<String>> commit;
  bool success;
  bool updated;
  bool restartRequired;
  bool dirty;
  int ahead;
  int behind;
  String state;
  String error;
  String reason;

  bool get hasError => state == 'error' || error.isNotEmpty;
  bool get canUpdate =>
      isUpdate && !hasError && !dirty && ahead == 0 && !restartRequired;

  String get statusText {
    if (hasError) return error.isNotEmpty ? error : '更新检查失败';
    if (restartRequired) return '更新已应用，等待后端重启';
    if (state == 'waiting') return reason.isNotEmpty ? reason : '等待任务空闲';
    if (dirty || ahead > 0 || state == 'blocked') {
      return reason.isNotEmpty
          ? reason
          : (updateAvailable ? '发现新版本，当前无法更新' : '当前没有可应用的更新');
    }
    if (updated) return '更新已应用';
    if (updateAvailable) return '发现新版本';
    if (state == 'checked' || latestCommit.isNotEmpty) return '当前已是最新版本';
    return '尚未获取更新信息';
  }
}
