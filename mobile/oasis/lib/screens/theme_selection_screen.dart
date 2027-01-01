import 'package:flutter/material.dart';
import 'package:oasis/models/gradient_theme.dart';
import 'package:oasis/providers/theme_provider.dart';
import 'package:oasis/screens/theme_customizer_screen.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:provider/provider.dart';

class ThemeSelectionScreen extends StatelessWidget {
  const ThemeSelectionScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Consumer<ThemeProvider>(
      builder: (context, themeProvider, _) {
        final current = themeProvider.currentTheme;
        return Scaffold(
          backgroundColor: p.background,
          appBar: AppBar(title: const Text('Themes')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
            children: [
              const OasisSectionHeader(title: 'Player atmosphere'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(OasisRadii.lg),
                  border: Border.all(color: p.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Motion speed',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          themeProvider.playerMotionSpeed <= 0.01
                              ? 'Static'
                              : '${(themeProvider.playerMotionSpeed * 100).round()}%',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: themeProvider.playerMotionSpeed,
                      activeColor: p.accent,
                      inactiveColor: p.border,
                      onChanged: themeProvider.setPlayerMotionSpeed,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Text(
                          'Glow intensity',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${(themeProvider.playerGlowIntensity * 100).round()}%',
                          style: TextStyle(
                            color: p.textSecondary,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: themeProvider.playerGlowIntensity,
                      activeColor: p.accent,
                      inactiveColor: p.border,
                      onChanged: themeProvider.setPlayerGlowIntensity,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final preset in const [
                          ('Static', 0.0, 0.45),
                          ('Calm', 0.28, 0.65),
                          ('Balanced', 0.48, 0.78),
                          ('Lively', 0.85, 0.95),
                        ])
                          ChoiceChip(
                            label: Text(preset.$1),
                            selected:
                                (themeProvider.playerMotionSpeed - preset.$2)
                                            .abs() <
                                        0.06 &&
                                    (themeProvider.playerGlowIntensity -
                                                preset.$3)
                                            .abs() <
                                        0.08,
                            onSelected: (_) {
                              themeProvider.setPlayerMotionSpeed(preset.$2);
                              themeProvider.setPlayerGlowIntensity(preset.$3);
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),
              const OasisSectionHeader(title: 'Studio'),
              const SizedBox(height: 12),
              ...themeProvider.studioThemes.map(
                (t) => _ThemeSwatchCard(
                  theme: t,
                  selected: current == t,
                  onTap: () => themeProvider.setTheme(t),
                ),
              ),
              const SizedBox(height: 20),
              const OasisSectionHeader(title: 'Cozy'),
              const SizedBox(height: 12),
              ...themeProvider.cozyThemes.map(
                (t) => _ThemeSwatchCard(
                  theme: t,
                  selected: current == t,
                  onTap: () => themeProvider.setTheme(t),
                ),
              ),
              if (themeProvider.customThemes.isNotEmpty) ...[
                const SizedBox(height: 24),
                const OasisSectionHeader(title: 'Custom themes'),
                const SizedBox(height: 12),
                ...List.generate(themeProvider.customThemes.length, (i) {
                  final t = themeProvider.customThemes[i];
                  return _ThemeSwatchCard(
                    theme: t,
                    selected: current == t,
                    onTap: () => themeProvider.setTheme(t),
                    onDelete: () => themeProvider.removeCustomTheme(i),
                  );
                }),
              ],
              const SizedBox(height: 24),
              SizedBox(
                height: 50,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OasisRadii.lg),
                    ),
                  ),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const ThemeCustomizerScreen(),
                    ),
                  ),
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    'Create custom theme',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ThemeSwatchCard extends StatelessWidget {
  final GradientTheme theme;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const _ThemeSwatchCard({
    required this.theme,
    required this.selected,
    required this.onTap,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final preview = OasisPalette.fromTheme(theme);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(OasisRadii.lg),
          onTap: onTap,
          child: Ink(
            height: 80,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(OasisRadii.lg),
              color: preview.background,
              border: Border.all(
                color: selected ? preview.accent : preview.border,
                width: selected ? 2.2 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: preview.shadow,
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: preview.accent,
                  ),
                  child: Icon(
                    preview.isDark
                        ? Icons.dark_mode_rounded
                        : Icons.wb_sunny_rounded,
                    color: preview.onAccent,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        theme.name,
                        style: TextStyle(
                          color: preview.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          _miniDot(preview.surface, preview.border),
                          const SizedBox(width: 4),
                          _miniDot(preview.surfaceSoft, preview.border),
                          const SizedBox(width: 4),
                          _miniDot(preview.accent, Colors.transparent),
                        ],
                      ),
                    ],
                  ),
                ),
                if (onDelete != null)
                  IconButton(
                    tooltip: 'Delete theme',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: preview.textSecondary,
                      size: 20,
                    ),
                    onPressed: onDelete,
                  ),
                if (selected)
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: preview.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      color: preview.onAccent,
                      size: 18,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _miniDot(Color color, Color border) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: border),
      ),
    );
  }
}
