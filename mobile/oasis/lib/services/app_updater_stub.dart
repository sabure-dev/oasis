import 'app_updater_types.dart';

bool get supportsInAppApkUpdate => false;

Future<String> getInstalledVersionLabel() async => 'Web';

Future<AppUpdateInfo?> checkForAppUpdate() async => null;

Future<bool> downloadAndInstallApk(
  AppUpdateInfo info, {
  required void Function(double progress) onProgress,
}) async =>
    false;
