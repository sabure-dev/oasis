import 'package:flutter/material.dart';
import 'package:oasis/models/gradient_theme.dart';
import 'package:oasis/providers/theme_provider.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/color_palette.dart';
import 'package:oasis/widgets/color_picker_button.dart';
import 'package:oasis/widgets/glass_card.dart';
import 'package:provider/provider.dart';

class ThemeCustomizerScreen extends StatefulWidget {
  final GradientTheme? initialTheme;

  const ThemeCustomizerScreen({this.initialTheme, super.key});

  @override
  State<ThemeCustomizerScreen> createState() => _ThemeCustomizerScreenState();
}

class _ThemeCustomizerScreenState extends State<ThemeCustomizerScreen> {
  late Color accentColor;
  late Color bgColor;
  late TextEditingController nameController;

  @override
  void initState() {
    super.initState();
    final theme =
        widget.initialTheme ?? context.read<ThemeProvider>().currentTheme;
    accentColor = theme.startColor;
    bgColor = theme.endColor;
    nameController = TextEditingController();
  }

  @override
  void dispose() {
    nameController.dispose();
    super.dispose();
  }

  void _showColorPicker(bool isAccent) {
    showDialog(
      context: context,
      builder: (_) => ColorPickerDialog(
        initialColor: isAccent ? accentColor : bgColor,
        onColorSelected: (color) {
          setState(() {
            if (isAccent) {
              accentColor = color;
            } else {
              bgColor = color;
            }
          });
        },
      ),
    );
  }

  Future<void> _saveTheme() async {
    final trimmed = nameController.text.trim();
    if (trimmed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a theme name')),
      );
      return;
    }

    final themeProvider = context.read<ThemeProvider>();
    final newTheme = GradientTheme(
      startColor: accentColor,
      endColor: bgColor,
      name: trimmed,
    );

    final saved = await themeProvider.addCustomTheme(newTheme);
    await themeProvider.setTheme(saved);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final preview = OasisPalette.fromTheme(
      GradientTheme(startColor: accentColor, endColor: bgColor, name: 'Preview'),
    );

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(title: const Text('Custom Theme')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        children: [
          Container(
            height: 160,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(OasisRadii.xl),
              color: preview.background,
              border: Border.all(color: preview.border),
              boxShadow: [
                BoxShadow(
                  color: preview.shadow,
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                OasisLogoMark(size: 46, accent: preview.accent),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        nameController.text.trim().isEmpty
                            ? 'Preview'
                            : nameController.text.trim(),
                        style: OasisText.sectionTitle
                            .copyWith(color: preview.textPrimary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        preview.isDark ? 'Dark palette' : 'Light palette',
                        style: OasisText.subtitle
                            .copyWith(color: preview.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          GlassCard(
            borderRadius: OasisRadii.xl,
            padding: const EdgeInsets.all(20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Column(
                  children: [
                    Text(
                      'Accent',
                      style: OasisText.subtitle.copyWith(color: p.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    ColorPickerButton(
                      color: accentColor,
                      onTap: () => _showColorPicker(true),
                    ),
                  ],
                ),
                Column(
                  children: [
                    Text(
                      'Background',
                      style: OasisText.subtitle.copyWith(color: p.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    ColorPickerButton(
                      color: bgColor,
                      onTap: () => _showColorPicker(false),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          TextField(
            controller: nameController,
            onChanged: (_) => setState(() {}),
            style: TextStyle(color: p.textPrimary),
            decoration: InputDecoration(
              labelText: 'Theme name',
              filled: true,
              fillColor: p.surface,
              prefixIcon: Icon(
                Icons.label_outline_rounded,
                color: p.textSecondary,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OasisRadii.lg),
                borderSide: BorderSide(color: p.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(OasisRadii.lg),
                borderSide: BorderSide(color: p.accent, width: 1.5),
              ),
            ),
          ),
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
              onPressed: _saveTheme,
              icon: const Icon(Icons.check_rounded),
              label: const Text(
                'Save & apply',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
