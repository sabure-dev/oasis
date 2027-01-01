import 'audio_picker_types.dart';

bool get supportsAudioFilePicker => false;

Future<List<PickedAudioFile>> pickAudioFiles() async => const [];
