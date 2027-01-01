import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

const MethodChannel _eqChannel = MethodChannel('com.oasis.music/equalizer');

class EqualizerPreset {
  final String name;
  final List<double> bands; // 5 bands in dB (-12..+12)

  const EqualizerPreset(this.name, this.bands);
}

const List<String> equalizerBandLabels = [
  '60 Hz',
  '230 Hz',
  '910 Hz',
  '3.6 kHz',
  '14 kHz',
];

const List<EqualizerPreset> equalizerPresets = [
  EqualizerPreset('Flat', [0, 0, 0, 0, 0]),
  EqualizerPreset('Bass Boost', [7, 4.5, 0, -0.5, 1]),
  EqualizerPreset('Vocal', [-2, -0.5, 4, 4.5, 1.5]),
  EqualizerPreset('Pop', [-1, 2.5, 4.5, 2, -1]),
  EqualizerPreset('Rock', [4.5, 2, -1, 2.5, 4.5]),
  EqualizerPreset('Acoustic', [3, 1.5, 1, 2.5, 3.5]),
  EqualizerPreset('Electronic', [5.5, 3, -0.5, 2, 5]),
  EqualizerPreset('Late Night', [2.5, 1, -1.5, -2.5, -1]),
];

class EqualizerService extends ChangeNotifier {
  EqualizerService._();
  static final EqualizerService instance = EqualizerService._();

  bool _enabled = false;
  String _presetName = 'Flat';
  List<double> _bands = [0, 0, 0, 0, 0];
  bool _hardwareActive = false;
  bool _loaded = false;

  bool get enabled => _enabled;
  String get presetName => _presetName;
  List<double> get bands => List.unmodifiable(_bands);
  bool get hardwareActive => _hardwareActive;
  bool get isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  Future<File?> _configFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationSupportDirectory();
      await dir.create(recursive: true);
      return File('${dir.path}/.oasis_eq.json');
    } catch (_) {
      return null;
    }
  }

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final f = await _configFile();
      if (f != null && await f.exists()) {
        final raw = jsonDecode(await f.readAsString());
        if (raw is Map) {
          _enabled = raw['enabled'] == true;
          _presetName = (raw['preset'] ?? 'Flat').toString();
          final b = raw['bands'];
          if (b is List && b.length == 5) {
            _bands = b
                .map((e) => ((e as num?)?.toDouble() ?? 0.0).clamp(-12.0, 12.0))
                .toList();
          }
        }
      }
    } catch (e) {
      debugPrint('EQ load warning: $e');
    }
    await _applyToHardware();
    notifyListeners();
  }

  Future<void> _persist() async {
    try {
      final f = await _configFile();
      if (f == null) return;
      await f.writeAsString(
        jsonEncode({
          'enabled': _enabled,
          'preset': _presetName,
          'bands': _bands,
        }),
      );
    } catch (e) {
      debugPrint('EQ save warning: $e');
    }
  }

  Future<void> _applyToHardware() async {
    if (!isAndroid) return;
    try {
      final ok = await _eqChannel.invokeMethod<bool>('apply', {
        'enabled': _enabled,
        'bandsDb': _bands,
      });
      _hardwareActive = ok == true;
    } catch (_) {
      _hardwareActive = false;
    }
  }

  Future<void> setEnabled(bool value) async {
    _enabled = value;
    await _applyToHardware();
    await _persist();
    notifyListeners();
  }

  Future<void> selectPreset(EqualizerPreset preset) async {
    _presetName = preset.name;
    _bands = List<double>.from(preset.bands);
    if (!_enabled && preset.name != 'Flat') {
      _enabled = true;
    }
    await _applyToHardware();
    await _persist();
    notifyListeners();
  }

  Future<void> setBand(int index, double db) async {
    if (index < 0 || index >= _bands.length) return;
    _bands[index] = db.clamp(-12.0, 12.0);
    _presetName = 'Custom';
    if (!_enabled) _enabled = true;
    await _applyToHardware();
    await _persist();
    notifyListeners();
  }

  Future<void> reset() async {
    _presetName = 'Flat';
    _bands = [0, 0, 0, 0, 0];
    _enabled = false;
    await _applyToHardware();
    await _persist();
    notifyListeners();
  }
}
