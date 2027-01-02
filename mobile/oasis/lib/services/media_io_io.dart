import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const MethodChannel _mediaChannel = MethodChannel('com.oasis.music/media');

bool get supportsLocalImagePicker => false;

bool get supportsAudioExport => true;

Future<String?> pickCoverImageAsDataUri() async => null;

/// Saves a generated PNG quote card directly into the Gallery (`Pictures/Oasis`)
/// on Android via MediaStore, or into `~/Downloads` on macOS/desktop.
Future<String?> savePngBytes(String filename, Uint8List bytes) async {
  final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  if (Platform.isAndroid) {
    final saved = await _mediaChannel.invokeMethod<String>(
      'saveImageToGallery',
      {'bytes': bytes, 'filename': safeName},
    );
    if (saved != null && saved.isNotEmpty) return saved;
  }
  Directory? targetDir;
  if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
    targetDir = await getDownloadsDirectory();
  }
  targetDir ??= await getApplicationSupportDirectory();
  final file = File('${targetDir.path}/$safeName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

/// Exports a locally downloaded audio file to user-visible storage:
/// `Music/Oasis` on Android (via MediaStore) or `~/Downloads/Oasis` on macOS/desktop.
Future<String?> saveAudioFileToDevice({
  required String sourcePath,
  required String filename,
}) async {
  final safeName = filename.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_').trim();
  final finalName = safeName.isEmpty ? 'track.mp3' : safeName;
  if (Platform.isAndroid) {
    return _mediaChannel.invokeMethod<String>(
      'saveAudioToMusic',
      {'sourcePath': sourcePath, 'filename': finalName},
    );
  }
  final src = File(sourcePath);
  if (!await src.exists()) return null;
  Directory? baseDir;
  if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
    baseDir = await getDownloadsDirectory();
  }
  baseDir ??= await getApplicationSupportDirectory();
  final outDir = Directory('${baseDir.path}/Oasis');
  if (!await outDir.exists()) {
    await outDir.create(recursive: true);
  }
  final target = File('${outDir.path}/$finalName');
  await src.copy(target.path);
  return target.path;
}
