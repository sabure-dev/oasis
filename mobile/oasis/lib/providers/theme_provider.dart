import 'package:flutter/material.dart';
import 'package:oasis/models/gradient_theme.dart';
import 'package:oasis/services/local_store.dart';

class ThemeProvider extends ChangeNotifier {
  final LocalStore store;
  late GradientTheme _currentTheme;
  final List<GradientTheme> _studioThemes = [];
  final List<GradientTheme> _cozyThemes = [];
  final List<GradientTheme> _customThemes = [];

  static const Map<String, String> _legacyNameMap = {
    'Крем': 'Cream',
    'Лаванда': 'Lavender',
    'Матча': 'Matcha',
    'Персик': 'Peach',
    'Ночь': 'Night',
  };

  ThemeProvider({required this.store}) {
    _initializePresets();
  }

  void _initializePresets() {
    _studioThemes.addAll(const [
      GradientTheme(
        name: 'Obsidian',
        startColor: Color(0xFF4F8CFF),
        endColor: Color(0xFF0D0E12),
        surfaceColor: Color(0xFF16181F),
        surfaceSoftColor: Color(0xFF1E212B),
        textPrimaryColor: Color(0xFFF2F4F8),
        textSecondaryColor: Color(0xFF9AA3B5),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Midnight',
        startColor: Color(0xFF7C8CFF),
        endColor: Color(0xFF0B0E1A),
        surfaceColor: Color(0xFF151A2E),
        surfaceSoftColor: Color(0xFF1E2540),
        textPrimaryColor: Color(0xFFEEF1FF),
        textSecondaryColor: Color(0xFF9BA5C7),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Carbon',
        startColor: Color(0xFFF59E0B),
        endColor: Color(0xFF09090B),
        surfaceColor: Color(0xFF151519),
        surfaceSoftColor: Color(0xFF1F1F26),
        textPrimaryColor: Color(0xFFFAFAFA),
        textSecondaryColor: Color(0xFFA1A1AA),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Abyss',
        startColor: Color(0xFF2DD4BF),
        endColor: Color(0xFF081418),
        surfaceColor: Color(0xFF112329),
        surfaceSoftColor: Color(0xFF193038),
        textPrimaryColor: Color(0xFFECFDFB),
        textSecondaryColor: Color(0xFF8EB8B3),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Wine',
        startColor: Color(0xFFE06B88),
        endColor: Color(0xFF160C11),
        surfaceColor: Color(0xFF24141C),
        surfaceSoftColor: Color(0xFF321C27),
        textPrimaryColor: Color(0xFFFDF2F5),
        textSecondaryColor: Color(0xFFC49AA6),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Plum',
        startColor: Color(0xFFC084FC),
        endColor: Color(0xFF130D1B),
        surfaceColor: Color(0xFF20172C),
        surfaceSoftColor: Color(0xFF2C203C),
        textPrimaryColor: Color(0xFFF6F1FF),
        textSecondaryColor: Color(0xFFB5A3C9),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Graphite',
        startColor: Color(0xFFE5E7EB),
        endColor: Color(0xFF141416),
        surfaceColor: Color(0xFF1E1E22),
        surfaceSoftColor: Color(0xFF27272D),
        textPrimaryColor: Color(0xFFEDEDEF),
        textSecondaryColor: Color(0xFF9C9CA8),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Nord',
        startColor: Color(0xFF88C0D0),
        endColor: Color(0xFF242933),
        surfaceColor: Color(0xFF2E3440),
        surfaceSoftColor: Color(0xFF3B4252),
        textPrimaryColor: Color(0xFFECEFF4),
        textSecondaryColor: Color(0xFFA7B4C9),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Evergreen',
        startColor: Color(0xFF34B27B),
        endColor: Color(0xFF101A17),
        surfaceColor: Color(0xFF182621),
        surfaceSoftColor: Color(0xFF22342E),
        textPrimaryColor: Color(0xFFECF5F1),
        textSecondaryColor: Color(0xFF9BB5AA),
        isDarkOverride: true,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Paper',
        startColor: Color(0xFF18181B),
        endColor: Color(0xFFF4F4F5),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFFAFAFA),
        textPrimaryColor: Color(0xFF18181B),
        textSecondaryColor: Color(0xFF52525B),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Slate',
        startColor: Color(0xFF2563EB),
        endColor: Color(0xFFEFF3F8),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFF6F9FC),
        textPrimaryColor: Color(0xFF1E293B),
        textSecondaryColor: Color(0xFF475569),
        isDarkOverride: false,
        isPreset: true,
      ),
    ]);

    _cozyThemes.addAll(const [
      GradientTheme(
        name: 'Cream',
        startColor: Color(0xFFDE9537),
        endColor: Color(0xFFF6EFEA),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFFAF4EF),
        textPrimaryColor: Color(0xFF6B4D44),
        textSecondaryColor: Color(0xFF94746A),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Lavender',
        startColor: Color(0xFF8B6EC4),
        endColor: Color(0xFFF2EEFA),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFF7F4FC),
        textPrimaryColor: Color(0xFF4D426B),
        textSecondaryColor: Color(0xFF7B6E99),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Matcha',
        startColor: Color(0xFF69A866),
        endColor: Color(0xFFEDF4EC),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFF4F9F3),
        textPrimaryColor: Color(0xFF3E5940),
        textSecondaryColor: Color(0xFF6A856C),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Peach',
        startColor: Color(0xFFE47F55),
        endColor: Color(0xFFFDF0E7),
        surfaceColor: Color(0xFFFFFFFF),
        surfaceSoftColor: Color(0xFFFFF7F2),
        textPrimaryColor: Color(0xFF6E463B),
        textSecondaryColor: Color(0xFF9E6E61),
        isDarkOverride: false,
        isPreset: true,
      ),
      GradientTheme(
        name: 'Night',
        startColor: Color(0xFFF0A94E),
        endColor: Color(0xFF211D28),
        surfaceColor: Color(0xFF2E2837),
        surfaceSoftColor: Color(0xFF3A3245),
        textPrimaryColor: Color(0xFFF5ECE6),
        textSecondaryColor: Color(0xFFC2B3C9),
        isDarkOverride: true,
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

  Future<void> initialize() async {
    _customThemes
      ..clear()
      ..addAll(store.getCustomThemes());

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

    _currentTheme = matched ?? _cozyThemes.first;
    notifyListeners();
  }

  Future<void> setTheme(GradientTheme theme) async {
    _currentTheme = theme;
    await store.setCurrentTheme(id: theme.id, name: theme.name);
    notifyListeners();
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
