import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

Future<Directory> _uploadsDir() async {
  final base = Platform.isMacOS
      ? await getApplicationSupportDirectory()
      : await getApplicationDocumentsDirectory();
  final dir = Directory('${base.path}/oasis_uploads');
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }
  return dir;
}

/// Saves audio bytes locally in the app documents directory (never hits server).
Future<String> saveLocalAudioBytes({
  required String id,
  required Uint8List bytes,
  required String filename,
}) async {
  final dir = await _uploadsDir();
  final dot = filename.lastIndexOf('.');
  final ext = (dot >= 0 && filename.length - dot <= 6)
      ? filename.substring(dot).toLowerCase()
      : '.mp3';
  final safeId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  final file = File('${dir.path}/$safeId$ext');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

/// Returns a playable local path (file path on native).
Future<String?> resolveLocalAudioUrl(String id, {String? fallbackPath}) async {
  if (fallbackPath != null &&
      fallbackPath.isNotEmpty &&
      await File(fallbackPath).exists()) {
    return fallbackPath;
  }
  final dir = await _uploadsDir();
  final safeId = id.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  await for (final entity in dir.list()) {
    if (entity is File && entity.uri.pathSegments.last.startsWith(safeId)) {
      return entity.path;
    }
  }
  return null;
}

Future<void> deleteLocalAudio(String id, {String? fallbackPath}) async {
  if (fallbackPath != null && fallbackPath.isNotEmpty) {
    final f = File(fallbackPath);
    if (await f.exists()) {
      await f.delete();
      return;
    }
  }
  final path = await resolveLocalAudioUrl(id);
  if (path != null) {
    final f = File(path);
    if (await f.exists()) await f.delete();
  }
}
