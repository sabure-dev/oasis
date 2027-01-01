import 'dart:typed_data';

class PickedAudioFile {
  final String name;
  final Uint8List bytes;

  const PickedAudioFile({required this.name, required this.bytes});
}
