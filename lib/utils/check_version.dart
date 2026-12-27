import 'package:oasx/service/app_update/app_version_utils.dart';

Future<String> getCurrentVersion() async {
  return AppVersionUtils.getCurrentVersion();
}

bool compareVersion(String current, String latest) {
  return AppVersionUtils.compareVersion(current, latest);
}
