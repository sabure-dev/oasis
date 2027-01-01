import 'dart:io';

import 'package:path_provider/path_provider.dart';

Future<String?> readStoreString(String key) async {
  final dir = await getApplicationDocumentsDirectory();
  final file = File('${dir.path}/$key');
  if (!await file.exists()) return null;
  return file.readAsString();
}

Future<void> writeStoreString(String key, String value) async {
  final dir = await getApplicationDocumentsDirectory();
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
  final dir = await getApplicationDocumentsDirectory();
  return dir.path;
}

bool get isAndroidPlatform => Platform.isAndroid;
