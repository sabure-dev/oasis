import 'app_updater_types.dart';

bool get supportsInAppApkUpdate => false;

Future<String> getInstalledVersionLabel() async => 'Web';

Future<AppUpdateInfo?> checkForAppUpdate() async => null;

Future<AppUpdateResult> downloadAndInstallApk(
  AppUpdateInfo info, {
  required void Function(double progress) onProgress,
}) async =>
    const AppUpdateResult(ok: false, error: 'Unsupported platform');
