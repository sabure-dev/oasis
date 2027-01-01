import 'package:flutter/material.dart';
import 'package:oasis/services/equalizer_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';

class EqualizerSheet extends StatefulWidget {
  const EqualizerSheet({super.key});

  static Future<void> show(BuildContext context) async {
    await EqualizerService.instance.init();
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const EqualizerSheet(),
    );
  }

  @override
  State<EqualizerSheet> createState() => _EqualizerSheetState();
}

class _EqualizerSheetState extends State<EqualizerSheet> {
  final EqualizerService _eq = EqualizerService.instance;

  @override
  void initState() {
    super.initState();
    _eq.addListener(_onChanged);
  }

  @override
  void dispose() {
    _eq.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final statusText = _eq.isAndroid
        ? (_eq.enabled
            ? (_eq.hardwareActive
                ? 'Active on device audio output'
                : 'Enabled · Audio effect unavailable on this device')
            : 'Off · Flat response')
        : 'Preset saved · Hardware EQ applies on Android';

    return AppleGlassSheet(
      tintColor: p.accent,
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 22),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.tune_rounded, color: p.accent, size: 22),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Equalizer',
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      Text(
                        statusText,
                        style:
                            OasisText.caption.copyWith(color: p.textSecondary),
                      ),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: _eq.enabled,
                  activeTrackColor: p.accent,
                  onChanged: _eq.setEnabled,
                ),
              ],
            ),
            const SizedBox(height: 16),
            // Preset selector chips
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: equalizerPresets.map((preset) {
                  final selected = _eq.presetName == preset.name;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      selected: selected,
                      showCheckmark: false,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        preset.name,
                        style: TextStyle(
                          color: selected ? p.onAccent : p.textPrimary,
                          fontSize: 12.5,
                          fontWeight:
                              selected ? FontWeight.w700 : FontWeight.w600,
                        ),
                      ),
                      selectedColor: p.accent,
                      backgroundColor: p.surfaceSoft,
                      side: BorderSide(color: selected ? p.accent : p.border),
                      onSelected: (_) => _eq.selectPreset(preset),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 20),
            // 5-band vertical sliders
            SizedBox(
              height: 210,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: List.generate(5, (i) {
                  final db = _eq.bands[i];
                  final label = equalizerBandLabels[i];
                  final dbText = db > 0.05
                      ? '+${db.toStringAsFixed(0)}'
                      : db.toStringAsFixed(0);
                  return Expanded(
                    child: Column(
                      children: [
                        Text(
                          '$dbText dB',
                          style: OasisText.caption.copyWith(
                            color: _eq.enabled ? p.accent : p.textTertiary,
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(height: 4),
                        Expanded(
                          child: RotatedBox(
                            quarterTurns: 3,
                            child: SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: _eq.enabled
                                    ? p.accent
                                    : p.textTertiary.withValues(alpha: 0.4),
                                inactiveTrackColor: p.border,
                                thumbColor:
                                    _eq.enabled ? p.accent : p.textTertiary,
                                trackHeight: 4,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 7,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 15,
                                ),
                              ),
                              child: Slider(
                                min: -12,
                                max: 12,
                                divisions: 24,
                                value: db,
                                onChanged: (v) => _eq.setBand(i, v),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          label,
                          style: OasisText.caption.copyWith(
                            color: p.textSecondary,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: _eq.reset,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Reset flat'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
