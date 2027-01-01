import 'package:flutter/material.dart';
import 'package:oasis/models/gradient_theme.dart';
import 'package:oasis/services/local_store.dart';

class ThemeProvider extends ChangeNotifier {
  final LocalStore store;
  late GradientTheme _currentTheme;
  final List<GradientTheme> _studioThemes = [];
  final List<GradientTheme> _cozyThemes = [];
  final List<GradientTheme> _customThemes = [];
  double _playerMotionSpeed = 0.32;
  double _playerGlowIntensity = 0.70;

  static const Map<String, String> _legacyNameMap = {
    'Крем': 'Sand',
    'Cream': 'Sand',
    'Лаванда': 'Blossom',
    'Lavender': 'Dusk',
    'Матча': 'Sage',
    'Matcha': 'Sage',
    'Персик': 'Amber',
    'Peach': 'Amber',
    'Ночь': 'Dusk',
    'Night': 'Espresso',
    'Obsidian': 'Oasis',
    'Midnight': 'Dusk',
    'Carbon': 'Espresso',
    'Abyss': 'Oasis',
    'Wine': 'Rosewood',
    'Plum': 'Dusk',
    'Graphite': 'Mono',
    'Nord': 'Tokyo',
    'Evergreen': 'Forest',
    'Paper': 'Linen',
    'Slate': 'Cloud',
  };

  ThemeProvider({required this.store}) {
    _initializePresets();
  }

  void _initializePresets() {
    _studioThemes.addAll(const [
      GradientTheme(
        name: 'Oasis',
        startColor: Color(0xFF68C7B8),
        endColor: Color(0xFF0D0D10),
        surfaceColor: Color(0xFF15161B),
        surfaceSoftColor: Color(0xFF1E2026),
        textPrimaryColor: Color(0xFFF3F4F6),
        textSecondaryColor: Color(0xFF9A9FA8),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Dusk',
        startColor: Color(0xFF9AA6E6),
        endColor: Color(0xFF111219),
        surfaceColor: Color(0xFF191B25),
        surfaceSoftColor: Color(0xFF222533),
        textPrimaryColor: Color(0xFFF1F2F9),
        textSecondaryColor: Color(0xFF989EB8),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Espresso',
        startColor: Color(0xFFD9A773),
        endColor: Color(0xFF130F0D),
        surfaceColor: Color(0xFF1D1714),
        surfaceSoftColor: Color(0xFF271F1B),
        textPrimaryColor: Color(0xFFF5EFE9),
        textSecondaryColor: Color(0xFFB39F8E),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Forest',
        startColor: Color(0xFF78B89A),
        endColor: Color(0xFF0E1311),
        surfaceColor: Color(0xFF161E1B),
        surfaceSoftColor: Color(0xFF1F2A25),
        textPrimaryColor: Color(0xFFEDF5F1),
        textSecondaryColor: Color(0xFF93AA9F),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Rosewood',
        startColor: Color(0xFFD88A9E),
        endColor: Color(0xFF150F12),
        surfaceColor: Color(0xFF20171C),
        surfaceSoftColor: Color(0xFF2B1F26),
        textPrimaryColor: Color(0xFFF7EEF1),
        textSecondaryColor: Color(0xFFB89BA5),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Mono',
        startColor: Color(0xFFE4E4E7),
        endColor: Color(0xFF0E0E10),
        surfaceColor: Color(0xFF18181B),
        surfaceSoftColor: Color(0xFF222226),
        textPrimaryColor: Color(0xFFFAFAFA),
        textSecondaryColor: Color(0xFF9A9AA3),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Tokyo',
        startColor: Color(0xFF7AA2F7),
        endColor: Color(0xFF161822),
        surfaceColor: Color(0xFF1F2230),
        surfaceSoftColor: Color(0xFF282C3E),
        textPrimaryColor: Color(0xFFECEFF8),
        textSecondaryColor: Color(0xFF97A1BC),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Cedar',
        startColor: Color(0xFFD18266),
        endColor: Color(0xFF151210),
        surfaceColor: Color(0xFF1F1A17),
        surfaceSoftColor: Color(0xFF29221E),
        textPrimaryColor: Color(0xFFF6EFEA),
        textSecondaryColor: Color(0xFFB39E92),
        isDarkOverride: true,
        isPreset: true,
      ),
    ]);

    _cozyThemes.addAll(const [
      GradientTheme(
        name: 'Sand',
        startColor: Color(0xFF4E8A7E),
        endColor: Color(0xFFF5F1EB),
        surfaceColor: Color(0xFFFCF9F5),
        surfaceSoftColor: Color(0xFFEEE8DF),
        textPrimaryColor: Color(0xFF262320),
        textSecondaryColor: Color(0xFF6B655D),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Linen',
        startColor: Color(0xFF1F1B18),
        endColor: Color(0xFFF6F4F1),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFECE9E4),
        textPrimaryColor: Color(0xFF1B1917),
        textSecondaryColor: Color(0xFF68635E),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Blossom',
        startColor: Color(0xFFB86678),
        endColor: Color(0xFFF8F1F3),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFF0E4E8),
        textPrimaryColor: Color(0xFF332126),
        textSecondaryColor: Color(0xFF7D6269),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Sage',
        startColor: Color(0xFF4F7D5E),
        endColor: Color(0xFFEEF3EF),
        surfaceColor: Color(0xFFFAFCFA),
        surfaceSoftColor: Color(0xFFE3EBE5),
        textPrimaryColor: Color(0xFF1E2B22),
        textSecondaryColor: Color(0xFF5D6F62),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Cloud',
        startColor: Color(0xFF3B62A8),
        endColor: Color(0xFFF1F4F8),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFE4EAF2),
        textPrimaryColor: Color(0xFF1B2433),
        textSecondaryColor: Color(0xFF5B677B),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Amber',
        startColor: Color(0xFFC07A35),
        endColor: Color(0xFFFBF4EA),
        surfaceColor: Color(0xFFFFFCF7),
        surfaceSoftColor: Color(0xFFF2E7D8),
        textPrimaryColor: Color(0xFF332517),
        textSecondaryColor: Color(0xFF7D6750),
        isDarkOverride: false,
        isPreset: true,
      ),
    ]);

    _currentTheme = _studioThemes.first;
  }

  List<GradientTheme> get studioThemes => List.unmodifiable(_studioThemes);
  List<GradientTheme> get cozyThemes => List.unmodifiable(_cozyThemes);
  List<GradientTheme> get presetThemes =>
      List.unmodifiable([..._studioThemes, ..._cozyThemes]);
  List<GradientTheme> get customThemes => List.unmodifiable(_customThemes);
  List<GradientTheme> get allThemes =>
      [..._studioThemes, ..._cozyThemes, ..._customThemes];

  GradientTheme get currentTheme => _currentTheme;
  double get playerMotionSpeed => _playerMotionSpeed;
  double get playerGlowIntensity => _playerGlowIntensity;

  Future<void> initialize() async {
    _customThemes
      ..clear()
      ..addAll(store.getCustomThemes());
    _playerMotionSpeed = store.playerMotionSpeed;
    _playerGlowIntensity = store.playerGlowIntensity;

    final savedId = store.currentThemeId;
    final rawName = store.currentThemeName;
    final savedName = rawName != null ? (_legacyNameMap[rawName] ?? rawName) : null;

    GradientTheme? matched;
    if (savedId != null) {
      for (final t in _customThemes) {
        if (t.id == savedId) {
          matched = t;
          break;
        }
      }
    }
    if (matched == null && savedName != null) {
      for (final t in presetThemes) {
        if (t.name == savedName) {
          matched = t;
          break;
        }
      }
    }

    _currentTheme = matched ?? _studioThemes.first;
    notifyListeners();
  }

  Future<void> setTheme(GradientTheme theme) async {
    _currentTheme = theme;
    await store.setCurrentTheme(id: theme.id, name: theme.name);
    notifyListeners();
  }

  Future<void> setPlayerMotionSpeed(double speed) async {
    _playerMotionSpeed = speed.clamp(0.0, 1.0);
    notifyListeners();
    await store.setPlayerMotionSpeed(_playerMotionSpeed);
  }

  Future<void> setPlayerGlowIntensity(double intensity) async {
    _playerGlowIntensity = intensity.clamp(0.0, 1.0);
    notifyListeners();
    await store.setPlayerGlowIntensity(_playerGlowIntensity);
  }

  Future<GradientTheme> addCustomTheme(GradientTheme theme) async {
    final saved = await store.addCustomTheme(theme);
    _customThemes
      ..clear()
      ..addAll(store.getCustomThemes());
    notifyListeners();
    return saved;
  }

  Future<void> removeCustomTheme(int index) async {
    if (index < 0 || index >= _customThemes.length) return;
    final removed = _customThemes[index];
    await store.removeCustomThemeByIndex(index);
    _customThemes
      ..clear()
      ..addAll(store.getCustomThemes());
    if (_currentTheme.id != null && _currentTheme.id == removed.id) {
      _currentTheme = _studioThemes.first;
    }
    notifyListeners();
  }
}
