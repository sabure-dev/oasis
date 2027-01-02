import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'app_updater_types.dart';

const String _githubReleasesListUrl =
    'https://api.github.com/repos/sabure-dev/oasis/releases?per_page=10';
const MethodChannel _updaterChannel = MethodChannel('com.oasis.music/updater');

final Dio _updateDio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(minutes: 4),
    headers: const {'Accept': 'application/vnd.github+json'},
  ),
);

bool get supportsInAppApkUpdate => Platform.isAndroid || Platform.isMacOS;

Future<String> getInstalledVersionLabel() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return '${info.version}+${info.buildNumber}';
  } catch (_) {
    return '1.0.0+1';
  }
}

Future<AppUpdateInfo?> checkForAppUpdate() async {
  if (!supportsInAppApkUpdate) return null;
  try {
    final current = await getInstalledVersionLabel();
    final resp = await _updateDio.get<dynamic>(_githubReleasesListUrl);
    if (resp.data is! List) return null;
    final wantedExt = Platform.isMacOS ? '.dmg' : '.apk';

    // Walk recent releases so a delayed/missing binary on one platform never
    // hides newer available releases for the current platform.
    for (final item in resp.data as List<dynamic>) {
      if (item is! Map) continue;
      final data = Map<String, dynamic>.from(item);
      if (data['draft'] == true || data['prerelease'] == true) continue;
      final tag = (data['tag_name'] ?? '').toString().trim();
      if (tag.isEmpty || !isRemoteVersionNewer(tag, current)) continue;

      final assets = data['assets'] as List<dynamic>? ?? const [];
      String? assetUrl;
      int sizeBytes = 0;
      for (final raw in assets) {
        if (raw is! Map) continue;
        final name = (raw['name'] ?? '').toString().toLowerCase();
        if (name.endsWith(wantedExt)) {
          assetUrl = raw['browser_download_url']?.toString();
          sizeBytes = (raw['size'] as num?)?.toInt() ?? 0;
          break;
        }
      }
      if (assetUrl == null || assetUrl.isEmpty) continue;

      return AppUpdateInfo(
        version: tag.replaceFirst(RegExp(r'^v', caseSensitive: false), ''),
        currentVersion: current,
        apkUrl: assetUrl,
        notes: (data['body'] ?? '').toString().trim(),
        sizeBytes: sizeBytes,
      );
    }
    return null;
  } catch (e) {
    debugPrint('Update check skipped: $e');
    return null;
  }
}

Future<AppUpdateResult> downloadAndInstallApk(
  AppUpdateInfo info, {
  required void Function(double progress) onProgress,
}) async {
  if (Platform.isMacOS) {
    return _downloadAndInstallMacDmg(info, onProgress: onProgress);
  }
  if (!Platform.isAndroid) {
    return const AppUpdateResult(ok: false, error: 'Unsupported platform');
  }
  try {
    // Store APK in internal app cache dir (no MANAGE_EXTERNAL_STORAGE needed).
    final dir = await getTemporaryDirectory();
    final safeVer = info.version.replaceAll(RegExp(r'[^a-zA-Z0-9._+-]'), '_');
    final filePath = '${dir.path}/oasis_$safeVer.apk';
    final file = File(filePath);
    if (await file.exists()) await file.delete();

    await _updateDio.download(
      info.apkUrl,
      filePath,
      options: Options(
        followRedirects: true,
        maxRedirects: 8,
        receiveTimeout: const Duration(minutes: 5),
        headers: const {'Accept': 'application/octet-stream'},
      ),
      onReceiveProgress: (received, total) {
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      },
    );

    if (!await file.exists() || await file.length() < 1024 * 1024) {
      return const AppUpdateResult(
        ok: false,
        error: 'Downloaded APK file looks incomplete. Please retry.',
      );
    }

    onProgress(1.0);
    final res = await _updaterChannel.invokeMethod<String>(
      'installApk',
      {'path': filePath},
    );
    if (res == 'ok') {
      return const AppUpdateResult(ok: true);
    }
    if (res == 'permission_requested') {
      return const AppUpdateResult(
        ok: false,
        error:
            'Turn on "Install unknown apps" in the screen that opened, then tap Update again.',
      );
    }
    final detail = (res ?? '').replaceFirst('error:', '').trim();
    return AppUpdateResult(
      ok: false,
      error: detail.isNotEmpty
          ? 'Installer error: $detail'
          : 'Could not launch Android package installer.',
    );
  } catch (e) {
    debugPrint('APK download/install failed: $e');
    return AppUpdateResult(
      ok: false,
      error: 'Download failed: ${e.toString().replaceFirst('Exception: ', '')}',
    );
  }
}

String _shQuote(String s) => "'${s.replaceAll("'", "'\\''")}'";

String? _currentMacAppBundlePath() {
  // e.g. /Applications/Oasis.app/Contents/MacOS/oasis -> /Applications/Oasis.app
  final exe = Platform.resolvedExecutable;
  final idx = exe.indexOf('.app/Contents/MacOS/');
  if (idx == -1) return null;
  return exe.substring(0, idx + 4);
}

Future<AppUpdateResult> _downloadAndInstallMacDmg(
  AppUpdateInfo info, {
  required void Function(double progress) onProgress,
}) async {
  String? dmgPath;
  try {
    final dir = await getTemporaryDirectory();
    final safeVer = info.version.replaceAll(RegExp(r'[^a-zA-Z0-9._+-]'), '_');
    dmgPath = '${dir.path}/oasis_$safeVer.dmg';
    final file = File(dmgPath);
    if (await file.exists()) await file.delete();

    await _updateDio.download(
      info.apkUrl,
      dmgPath,
      options: Options(
        followRedirects: true,
        maxRedirects: 8,
        receiveTimeout: const Duration(minutes: 5),
        headers: const {'Accept': 'application/octet-stream'},
      ),
      onReceiveProgress: (received, total) {
        if (total > 0) {
          onProgress((received / total).clamp(0.0, 1.0));
        }
      },
    );

    if (!await file.exists() || await file.length() < 1024 * 1024) {
      return const AppUpdateResult(
        ok: false,
        error: 'Downloaded DMG file looks incomplete. Please retry.',
      );
    }

    onProgress(1.0);
    final appPath = _currentMacAppBundlePath();
    final canAutoReplace = appPath != null &&
        !appPath.startsWith('/Volumes/') &&
        Directory(File(appPath).parent.path).existsSync();

    if (!canAutoReplace) {
      await Process.run('open', [dmgPath]);
      return const AppUpdateResult(
        ok: false,
        error:
            'Opened installer DMG. Drag Oasis.app into Applications to finish updating.',
      );
    }

    // Verify target parent directory is writable before quitting.
    try {
      final probe = File('${File(appPath).parent.path}/.oasis_write_probe');
      await probe.writeAsString('ok');
      await probe.delete();
    } catch (_) {
      await Process.run('open', [dmgPath]);
      return const AppUpdateResult(
        ok: false,
        error:
            'Opened installer DMG. Drag Oasis.app into Applications to finish updating.',
      );
    }

    final mountPoint = '${dir.path}/oasis_update_mount_$safeVer';
    await Directory(mountPoint).create(recursive: true);

    final attach = await Process.run('hdiutil', [
      'attach',
      '-nobrowse',
      '-readonly',
      '-mountpoint',
      mountPoint,
      dmgPath,
    ]);
    if (attach.exitCode != 0) {
      await Process.run('open', [dmgPath]);
      return const AppUpdateResult(
        ok: false,
        error:
            'Opened installer DMG. Drag Oasis.app into Applications to finish updating.',
      );
    }

    String? sourceApp;
    for (final entry in Directory(mountPoint).listSync()) {
      if (entry is Directory && entry.path.toLowerCase().endsWith('.app')) {
        sourceApp = entry.path;
        break;
      }
    }
    if (sourceApp == null) {
      await Process.run('hdiutil', ['detach', mountPoint, '-quiet']);
      await Process.run('open', [dmgPath]);
      return const AppUpdateResult(
        ok: false,
        error: 'Could not find Oasis.app inside the downloaded DMG.',
      );
    }

    // Detached helper waits for this process to exit, swaps the bundle, clears
    // quarantine (ad-hoc signed DMG), cleans up, and relaunches Oasis.
    final scriptPath = '${dir.path}/oasis_self_update.sh';
    final script = '''#!/bin/sh
PID=$pid
APP=${_shQuote(appPath)}
SRC=${_shQuote(sourceApp)}
MNT=${_shQuote(mountPoint)}
DMG=${_shQuote(dmgPath)}
SCRIPT=${_shQuote(scriptPath)}

while kill -0 "\$PID" 2>/dev/null; do
  sleep 0.2
done

rm -rf "\$APP"
ditto "\$SRC" "\$APP"
xattr -cr "\$APP" 2>/dev/null || true
hdiutil detach "\$MNT" -quiet 2>/dev/null || true
rmdir "\$MNT" 2>/dev/null || true
rm -f "\$DMG" "\$SCRIPT"
open "\$APP"
''';
    await File(scriptPath).writeAsString(script);
    await Process.run('chmod', ['+x', scriptPath]);
    await Process.start(
      '/bin/sh',
      [scriptPath],
      mode: ProcessStartMode.detached,
    );

    await Future<void>.delayed(const Duration(milliseconds: 250));
    exit(0);
  } catch (e) {
    debugPrint('macOS auto-update failed: $e');
    if (dmgPath != null && await File(dmgPath).exists()) {
      await Process.run('open', [dmgPath]);
      return const AppUpdateResult(
        ok: false,
        error:
            'Opened installer DMG manually. Drag Oasis.app into Applications to update.',
      );
    }
    return AppUpdateResult(
      ok: false,
      error: 'Update failed: ${e.toString().replaceFirst('Exception: ', '')}',
    );
  }
}
