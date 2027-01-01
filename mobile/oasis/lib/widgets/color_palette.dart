import 'package:flutter/material.dart';
import 'package:oasis/theme/oasis_tokens.dart';

class ColorPickerDialog extends StatefulWidget {
  final Color initialColor;
  final ValueChanged<Color> onColorSelected;

  const ColorPickerDialog({
    required this.initialColor,
    required this.onColorSelected,
    super.key,
  });

  @override
  State<ColorPickerDialog> createState() => _ColorPickerDialogState();
}

class _ColorPickerDialogState extends State<ColorPickerDialog> {
  final GlobalKey _pickerKey = GlobalKey();
  late Color selectedColor;
  late HSVColor hsvColor;

  @override
  void initState() {
    super.initState();
    selectedColor = widget.initialColor;
    hsvColor = HSVColor.fromColor(selectedColor);
  }

  void _updateColor(HSVColor newHsv) {
    setState(() {
      hsvColor = newHsv;
      selectedColor = newHsv.toColor();
    });
  }

  void _updateColorFromPosition(Offset position) {
    final renderBox =
        _pickerKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) return;
    final size = renderBox.size;
    final saturation = (position.dx / size.width).clamp(0.0, 1.0);
    final brightness = 1 - (position.dy / size.height).clamp(0.0, 1.0);
    _updateColor(hsvColor.withSaturation(saturation).withValue(brightness));
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: p.border),
          boxShadow: [
            BoxShadow(
              color: p.shadow,
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Pick Color',
              style: Theme.of(context)
                  .textTheme
                  .titleLarge
                  ?.copyWith(color: p.textPrimary),
            ),
            const SizedBox(height: 20),
            SizedBox(
              key: _pickerKey,
              height: 200,
              width: double.infinity,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: GestureDetector(
                  onPanDown: (d) => _updateColorFromPosition(d.localPosition),
                  onPanUpdate: (d) => _updateColorFromPosition(d.localPosition),
                  child: CustomPaint(
                    painter: ColorGradientPainter(hsvColor),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Hue', style: TextStyle(color: p.textSecondary)),
                const SizedBox(height: 8),
                SliderTheme(
                  data: const SliderThemeData(
                    trackHeight: 8,
                    thumbShape: RoundSliderThumbShape(enabledThumbRadius: 10),
                  ),
                  child: Slider(
                    value: hsvColor.hue,
                    onChanged: (value) => _updateColor(hsvColor.withHue(value)),
                    min: 0,
                    max: 360,
                    activeColor:
                        HSVColor.fromAHSV(1, hsvColor.hue, 1, 1).toColor(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              height: 52,
              decoration: BoxDecoration(
                color: selectedColor,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: p.border, width: 2),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      widget.onColorSelected(selectedColor);
                      Navigator.pop(context);
                    },
                    child: const Text('Select'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ColorGradientPainter extends CustomPainter {
  final HSVColor hsvColor;

  const ColorGradientPainter(this.hsvColor);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final pureHue = HSVColor.fromAHSV(1, hsvColor.hue, 1, 1).toColor();

    final saturationPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.centerLeft,
        end: Alignment.centerRight,
        colors: [Colors.white, pureHue],
      ).createShader(rect);
    canvas.drawRect(rect, saturationPaint);

    final valuePaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.transparent, Colors.black],
      ).createShader(rect);
    canvas.drawRect(rect, valuePaint);

    final indicatorX = hsvColor.saturation * size.width;
    final indicatorY = (1 - hsvColor.value) * size.height;
    canvas.drawCircle(
      Offset(indicatorX, indicatorY),
      8,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(ColorGradientPainter oldDelegate) {
    return oldDelegate.hsvColor != hsvColor;
  }
}
