import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

import 'app_updater_types.dart';

const String _githubReleasesLatestUrl =
    'https://api.github.com/repos/sabure-dev/oasis/releases/latest';
const MethodChannel _updaterChannel = MethodChannel('com.oasis.music/updater');

final Dio _updateDio = Dio(
  BaseOptions(
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(minutes: 4),
    headers: const {'Accept': 'application/vnd.github+json'},
  ),
);

bool get supportsInAppApkUpdate => Platform.isAndroid;

Future<String> getInstalledVersionLabel() async {
  try {
    final info = await PackageInfo.fromPlatform();
    return '${info.version}+${info.buildNumber}';
  } catch (_) {
    return '1.0.0+1';
  }
}

Future<AppUpdateInfo?> checkForAppUpdate() async {
  if (!Platform.isAndroid) return null;
  try {
    final current = await getInstalledVersionLabel();
    final resp = await _updateDio.get<dynamic>(_githubReleasesLatestUrl);
    if (resp.data is! Map) return null;
    final data = Map<String, dynamic>.from(resp.data as Map);
    final tag = (data['tag_name'] ?? '').toString().trim();
    if (tag.isEmpty || !isRemoteVersionNewer(tag, current)) return null;

    final assets = data['assets'] as List<dynamic>? ?? const [];
    String? apkUrl;
    int sizeBytes = 0;
    for (final raw in assets) {
      if (raw is! Map) continue;
      final name = (raw['name'] ?? '').toString().toLowerCase();
      if (name.endsWith('.apk')) {
        apkUrl = raw['browser_download_url']?.toString();
        sizeBytes = (raw['size'] as num?)?.toInt() ?? 0;
        break;
      }
    }
    if (apkUrl == null || apkUrl.isEmpty) return null;

    return AppUpdateInfo(
      version: tag.replaceFirst(RegExp(r'^v', caseSensitive: false), ''),
      currentVersion: current,
      apkUrl: apkUrl,
      notes: (data['body'] ?? '').toString().trim(),
      sizeBytes: sizeBytes,
    );
  } catch (e) {
    debugPrint('Update check skipped: $e');
    return null;
  }
}

Future<AppUpdateResult> downloadAndInstallApk(
  AppUpdateInfo info, {
  required void Function(double progress) onProgress,
}) async {
  if (!Platform.isAndroid) {
    return const AppUpdateResult(ok: false, error: 'Android only');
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
