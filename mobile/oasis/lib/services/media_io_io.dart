import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

bool get supportsLocalImagePicker => false;

Future<String?> pickCoverImageAsDataUri() async => null;

/// Saves a generated PNG quote card locally on macOS / Android and returns its path.
Future<String?> savePngBytes(String filename, Uint8List bytes) async {
  Directory? targetDir;
  if (Platform.isMacOS || Platform.isLinux || Platform.isWindows) {
    targetDir = await getDownloadsDirectory();
  }
  targetDir ??= await getApplicationSupportDirectory();
  final safeName = filename.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final file = File('${targetDir.path}/$safeName');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}
