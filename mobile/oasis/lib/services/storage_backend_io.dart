import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// On macOS (non-sandboxed), `getApplicationDocumentsDirectory()` points to
/// the user's real `~/Documents` folder and triggers a TCC permission prompt.
/// Use `getApplicationSupportDirectory()` there instead (`~/Library/Application Support`).
Future<Directory> _appDataDir() async {
  final dir = Platform.isMacOS
      ? await getApplicationSupportDirectory()
      : await getApplicationDocumentsDirectory();
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

Future<String?> readStoreString(String key) async {
  final dir = await _appDataDir();
  final file = File('${dir.path}/$key');
  if (!await file.exists()) return null;
  return file.readAsString();
}

Future<void> writeStoreString(String key, String value) async {
  final dir = await _appDataDir();
  final file = File('${dir.path}/$key');
  final tmpFile = File('${file.path}.tmp');
  await tmpFile.writeAsString(value, flush: true);
  await tmpFile.rename(file.path);
}

Future<bool> localFileExists(String path) async {
  return File(path).exists();
}

Future<int> localFileLength(String path) async {
  final file = File(path);
  if (!await file.exists()) return 0;
  return file.length();
}

Future<void> deleteLocalFile(String path) async {
  final file = File(path);
  if (await file.exists()) {
    await file.delete();
  }
}

Future<String?> getDownloadDirectoryPath() async {
  final dir = await _appDataDir();
  return dir.path;
}

bool get isAndroidPlatform => Platform.isAndroid;
