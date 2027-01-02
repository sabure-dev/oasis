import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:oasis/models/gradient_theme.dart';
import 'package:oasis/services/api_service.dart';

/// Reactive semantic palette attached to ThemeData so switching any Meowdoku-style
/// theme (Cream, Lavender, Matcha, Peach, Night, or Custom) immediately updates every surface.
class OasisPalette extends ThemeExtension<OasisPalette> {
  final Color background;
  final Color rail;
  final Color surface;
  final Color surfaceSoft;
  final Color transportBar;
  final Color textPrimary;
  final Color textSecondary;
  final Color textTertiary;
  final Color accent;
  final Color onAccent;
  final Color border;
  final Color shadow;
  final bool isDark;

  const OasisPalette({
    required this.background,
    required this.rail,
    required this.surface,
    required this.surfaceSoft,
    required this.transportBar,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.accent,
    required this.onAccent,
    required this.border,
    required this.shadow,
    required this.isDark,
  });

  static const Color danger = Color(0xFFD95B5B);
  static const Color success = Color(0xFF4CA86B);
  static const Color favorite = Color(0xFFE76B7E);

  /// Fallback palette (Cream) used in isolated widget tests without ThemeExtension.
  static const OasisPalette fallback = OasisPalette(
    background: Color(0xFFF6EFEA),
    rail: Color(0xFFFAF4EF),
    surface: Color(0xFFFFFFFF),
    surfaceSoft: Color(0xFFFAF4EF),
    transportBar: Color(0xFFFFFFFF),
    textPrimary: Color(0xFF6B4D44),
    textSecondary: Color(0xFF94746A),
    textTertiary: Color(0xFFB3968C),
    accent: Color(0xFFDE9537),
    onAccent: Colors.white,
    border: Color(0x1F6B4D44),
    shadow: Color(0x186B4D44),
    isDark: false,
  );

  factory OasisPalette.fromTheme(GradientTheme theme) {
    final isDark = theme.isDark;
    final bg = theme.endColor;
    final accent = theme.startColor;
    final surface = theme.surfaceColor ??
        (isDark
            ? Color.lerp(bg, Colors.white, 0.08)!
            : Colors.white);
    final surfaceSoft = theme.surfaceSoftColor ??
        (isDark
            ? Color.lerp(bg, Colors.white, 0.12)!
            : Color.lerp(bg, Colors.white, 0.45)!);
    final textPrimary = theme.textPrimaryColor ??
        (isDark ? const Color(0xFFF5ECE6) : const Color(0xFF4A3D39));
    final textSecondary = theme.textSecondaryColor ??
        textPrimary.withValues(alpha: isDark ? 0.74 : 0.72);
    final textTertiary = textPrimary.withValues(alpha: isDark ? 0.48 : 0.50);
    final rail = isDark
        ? Color.lerp(bg, Colors.black, 0.16)!
        : surfaceSoft;
    final transportBar = isDark
        ? Color.lerp(bg, Colors.black, 0.10)!
        : surface;
    final border = textPrimary.withValues(alpha: isDark ? 0.12 : 0.10);
    final shadow = isDark
        ? Colors.black.withValues(alpha: 0.30)
        : textPrimary.withValues(alpha: 0.09);
    final onAccent =
        accent.computeLuminance() > 0.62 ? const Color(0xFF2B221E) : Colors.white;

    return OasisPalette(
      background: bg,
      rail: rail,
      surface: surface,
      surfaceSoft: surfaceSoft,
      transportBar: transportBar,
      textPrimary: textPrimary,
      textSecondary: textSecondary,
      textTertiary: textTertiary,
      accent: accent,
      onAccent: onAccent,
      border: border,
      shadow: shadow,
      isDark: isDark,
    );
  }

  @override
  OasisPalette copyWith({
    Color? background,
    Color? rail,
    Color? surface,
    Color? surfaceSoft,
    Color? transportBar,
    Color? textPrimary,
    Color? textSecondary,
    Color? textTertiary,
    Color? accent,
    Color? onAccent,
    Color? border,
    Color? shadow,
    bool? isDark,
  }) {
    return OasisPalette(
      background: background ?? this.background,
      rail: rail ?? this.rail,
      surface: surface ?? this.surface,
      surfaceSoft: surfaceSoft ?? this.surfaceSoft,
      transportBar: transportBar ?? this.transportBar,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textTertiary: textTertiary ?? this.textTertiary,
      accent: accent ?? this.accent,
      onAccent: onAccent ?? this.onAccent,
      border: border ?? this.border,
      shadow: shadow ?? this.shadow,
      isDark: isDark ?? this.isDark,
    );
  }

  @override
  OasisPalette lerp(ThemeExtension<OasisPalette>? other, double t) {
    if (other is! OasisPalette) return this;
    return OasisPalette(
      background: Color.lerp(background, other.background, t)!,
      rail: Color.lerp(rail, other.rail, t)!,
      surface: Color.lerp(surface, other.surface, t)!,
      surfaceSoft: Color.lerp(surfaceSoft, other.surfaceSoft, t)!,
      transportBar: Color.lerp(transportBar, other.transportBar, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textTertiary: Color.lerp(textTertiary, other.textTertiary, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      border: Color.lerp(border, other.border, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      isDark: t < 0.5 ? isDark : other.isDark,
    );
  }
}

extension OasisContext on BuildContext {
  OasisPalette get oasis =>
      Theme.of(this).extension<OasisPalette>() ?? OasisPalette.fallback;
}

abstract final class OasisColors {
  static const Color danger = OasisPalette.danger;
  static const Color success = OasisPalette.success;
  static const Color favorite = OasisPalette.favorite;
}

abstract final class OasisRadii {
  static const double sm = 10;
  static const double md = 14;
  static const double lg = 18;
  static const double xl = 24;
  static const double pill = 999;
}

abstract final class OasisText {
  static const TextStyle brand = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.1,
  );

  static const TextStyle eyebrow = TextStyle(
    fontSize: 11,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.0,
  );

  static const TextStyle pageTitle = TextStyle(
    fontSize: 30,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.8,
    height: 1.12,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontSize: 21,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.4,
  );

  static const TextStyle body = TextStyle(
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  static const TextStyle subtitle = TextStyle(
    fontSize: 13,
    fontWeight: FontWeight.w400,
  );

  static const TextStyle caption = TextStyle(
    fontSize: 12,
    fontWeight: FontWeight.w500,
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

/// Cozy pastel mood chips (matching Meowdoku's warm aesthetic).
class OasisMood {
  final String label;
  final String query;
  final Color tint;

  const OasisMood(this.label, this.query, this.tint);
}

const List<OasisMood> oasisMoods = [
  OasisMood('For you', 'lofi chill', Color(0xFFDE9537)),
  OasisMood('Focus', 'ambient instrumental', Color(0xFF4FA29A)),
  OasisMood('Jazz', 'jazz quartet', Color(0xFF9D6E54)),
  OasisMood('Energize', 'synthwave electronic', Color(0xFFBA65A6)),
  OasisMood('Rock', 'indie rock live', Color(0xFFE77D6B)),
  OasisMood('Classical', 'classical piano', Color(0xFF7959AE)),
  OasisMood('Live', 'grateful dead live', Color(0xFF87C572)),
];

/// Warm Meowdoku-style genre palette (used on Explore).
const List<Color> meowdokuGenrePalette = [
  Color(0xFFDE9537), // Warm Amber
  Color(0xFF6BC0EF), // Sky Blue
  Color(0xFF4FA29A), // Teal
  Color(0xFFBA65A6), // Orchid
  Color(0xFFE77D6B), // Soft Coral
  Color(0xFF9D6E54), // Cocoa Brown
  Color(0xFF7959AE), // Cozy Violet
  Color(0xFF87C572), // Meadow Green
];

/// Soft reactive backdrop tinted directly by the active theme's background + accent.
class OasisBackdrop extends StatelessWidget {
  final Color startColor;
  final Color endColor;
  final Widget child;

  const OasisBackdrop({
    super.key,
    required this.startColor,
    required this.endColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.background,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(p.background, p.accent, p.isDark ? 0.14 : 0.08)!,
            p.background,
          ],
        ),
      ),
      child: child,
    );
  }
}

class OasisLogoMark extends StatelessWidget {
  final double size;
  final Color accent;

  const OasisLogoMark({
    super.key,
    this.size = 32,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _OasisLogoPainter(accent: accent),
      ),
    );
  }
}

class _OasisLogoPainter extends CustomPainter {
  final Color accent;

  const _OasisLogoPainter({required this.accent});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final rect = Offset.zero & size;
    final rrect = RRect.fromRectAndRadius(rect, Radius.circular(s * 0.28));

    // Clean flat matte badge — minimal, understated geometric mark
    final bgPaint = Paint()..color = accent.withValues(alpha: 0.14);
    final borderPaint = Paint()
      ..color = accent.withValues(alpha: 0.50)
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.045).clamp(1.0, 2.0);
    canvas.drawRRect(rrect, bgPaint);
    canvas.drawRRect(rrect.deflate(borderPaint.strokeWidth / 2), borderPaint);

    // Concentric acoustic ripple / vinyl ring with solid core dot
    final center = Offset(size.width / 2, size.height / 2);
    final ringPaint = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = (s * 0.075).clamp(1.6, 3.0)
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: s * 0.28),
      -0.6,
      5.0,
      false,
      ringPaint,
    );
    canvas.drawCircle(
      center,
      s * 0.105,
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(covariant _OasisLogoPainter oldDelegate) =>
      oldDelegate.accent != accent;
}

class OasisSectionHeader extends StatelessWidget {
  final String title;
  final String? eyebrow;
  final Widget? trailing;

  const OasisSectionHeader({
    super.key,
    required this.title,
    this.eyebrow,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (eyebrow != null) ...[
                Text(
                  eyebrow!.toUpperCase(),
                  style: OasisText.eyebrow.copyWith(color: p.textTertiary),
                ),
                const SizedBox(height: 3),
              ],
              Text(
                title,
                style: OasisText.sectionTitle.copyWith(color: p.textPrimary),
              ),
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

/// Unified album cover widget — automatically routes archive.org covers through
/// our backend CORS proxy on Web so CanvasKit renders every single artwork cleanly!
class OasisArtwork extends StatelessWidget {
  final String url;
  final double size;
  final double radius;
  final IconData fallbackIcon;
  final Color? fallbackColor;
  final Widget? overlay;

  const OasisArtwork({
    super.key,
    required this.url,
    required this.size,
    this.radius = OasisRadii.sm,
    this.fallbackIcon = Icons.music_note_rounded,
    this.fallbackColor,
    this.overlay,
  });

  static const List<(Color, Color)> _placeholderPalettes = [
    (Color(0xFF284B63), Color(0xFF162531)), // Deep slate ocean
    (Color(0xFF5E3A4C), Color(0xFF281922)), // Dusty rosewood
    (Color(0xFF315C4D), Color(0xFF162B24)), // Forest sage
    (Color(0xFF6B4D3B), Color(0xFF2D2018)), // Espresso sand
    (Color(0xFF3E4470), Color(0xFF1D2036)), // Twilight indigo
    (Color(0xFF6A4832), Color(0xFF2C1D14)), // Terracotta clay
    (Color(0xFF2E5954), Color(0xFF152927)), // Oasis teal
    (Color(0xFF533F66), Color(0xFF231A2C)), // Velvet plum
    (Color(0xFF5B553A), Color(0xFF262318)), // Warm olive brass
    (Color(0xFF475569), Color(0xFF1E2530)), // Graphite blue
  ];

  (Color, Color) _pickPalette(String seed, Color fallback, OasisPalette p) {
    if (seed.isEmpty) {
      return (
        fallback.withValues(alpha: p.isDark ? 0.55 : 0.42),
        Color.lerp(fallback, p.surface, 0.72)!,
      );
    }
    var hash = 0;
    for (var i = 0; i < seed.length; i++) {
      hash = (hash * 31 + seed.codeUnitAt(i)) & 0x7FFFFFFF;
    }
    final pair = _placeholderPalettes[hash % _placeholderPalettes.length];
    if (p.isDark) return pair;
    return (
      Color.lerp(pair.$1, Colors.white, 0.28)!,
      Color.lerp(pair.$2, Colors.white, 0.42)!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final baseColor = fallbackColor ?? p.accent;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    // Request small thumbnails only for tiny rows, medium for mid cards, and
    // full original resolution for search cards, featured shelves, and hero art.
    final int? requestWidth = size <= 72 ? 160 : (size <= 139 ? 360 : null);
    // Skip cacheWidth on Web so CanvasKit uses crisp native browser mipmapping
    // instead of soft software downscaling on 1x/1.5x monitors and flexible grids.
    final int? decodeWidth = kIsWeb
        ? null
        : (size * dpr.clamp(1.0, 3.0) * 1.25).round().clamp(96, 1400);
    final FilterQuality quality =
        size >= 120 ? FilterQuality.high : FilterQuality.medium;
    final resolved = ApiService.resolveCoverUrl(url, width: requestWidth);
    Uint8List? memoryBytes;
    if (url.startsWith('data:image/')) {
      final comma = url.indexOf(',');
      if (comma != -1) {
        try {
          memoryBytes = base64Decode(url.substring(comma + 1));
        } catch (_) {}
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (memoryBytes != null)
              Image.memory(
                memoryBytes,
                fit: BoxFit.cover,
                filterQuality: quality,
                errorBuilder: (_, __, ___) => _fallback(url, baseColor, p),
              )
            else if (resolved.isNotEmpty)
              Image.network(
                resolved,
                fit: BoxFit.cover,
                cacheWidth: decodeWidth,
                filterQuality: quality,
                errorBuilder: (_, __, ___) => _fallback(url, baseColor, p),
              )
            else
              _fallback(url, baseColor, p),
            if (overlay != null) overlay!,
          ],
        ),
      ),
    );
  }

  Widget _fallback(String seed, Color baseColor, OasisPalette p) {
    final colors = _pickPalette(seed, baseColor, p);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [colors.$1, colors.$2],
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Subtle geometric vinyl ring accent
          Container(
            width: size * 0.62,
            height: size * 0.62,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.12),
                width: (size * 0.018).clamp(1.0, 2.5),
              ),
            ),
          ),
          Icon(
            fallbackIcon,
            color: Colors.white.withValues(alpha: 0.72),
            size: (size * 0.34).clamp(18.0, 56.0),
          ),
        ],
      ),
    );
  }
}

/// Tactile favorite button inspired by Open UI Apple Music 1352194170.
class AnimatedFavoriteButton extends StatefulWidget {
  final bool isFavorite;
  final VoidCallback onPressed;
  final double size;
  final bool circularSurface;

  const AnimatedFavoriteButton({
    super.key,
    required this.isFavorite,
    required this.onPressed,
    this.size = 22,
    this.circularSurface = false,
  });

  @override
  State<AnimatedFavoriteButton> createState() => _AnimatedFavoriteButtonState();
}

class _AnimatedFavoriteButtonState extends State<AnimatedFavoriteButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 420),
    );
  }

  @override
  void didUpdateWidget(covariant AnimatedFavoriteButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!oldWidget.isFavorite && widget.isFavorite) {
      if (!MediaQuery.disableAnimationsOf(context)) {
        _controller.forward(from: 0.0);
      }
    } else if (oldWidget.isFavorite && !widget.isFavorite) {
      _controller.reset();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final defaultColor =
        widget.circularSurface ? Colors.white : context.oasis.textSecondary;

    final iconWidget = AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        final t = _controller.value;
        double scale = 1.0;
        if (!reducedMotion && t > 0 && t < 1) {
          if (t < 0.25) {
            scale = 1.0 - (0.22 * (t / 0.25));
          } else {
            final p = (t - 0.25) / 0.75;
            scale = 0.78 + 0.22 * Curves.elasticOut.transform(p);
          }
        }
        return CustomPaint(
          painter: (!reducedMotion && widget.isFavorite && t > 0.15 && t < 0.95)
              ? _SparkBurstPainter(
                  progress: ((t - 0.15) / 0.80).clamp(0.0, 1.0),
                )
              : null,
          child: Transform.scale(
            scale: scale,
            child: Icon(
              widget.isFavorite
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              color: widget.isFavorite ? OasisPalette.favorite : defaultColor,
              size: widget.size,
            ),
          ),
        );
      },
    );

    if (widget.circularSurface) {
      return Semantics(
        button: true,
        toggled: widget.isFavorite,
        label: widget.isFavorite ? 'Remove from favorites' : 'Add to favorites',
        child: Material(
          color: Colors.white.withValues(alpha: 0.18),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: widget.onPressed,
            child: SizedBox(
              width: 42,
              height: 42,
              child: Center(child: iconWidget),
            ),
          ),
        ),
      );
    }

    return IconButton(
      tooltip: widget.isFavorite ? 'Remove from favorites' : 'Add to favorites',
      onPressed: widget.onPressed,
      icon: iconWidget,
    );
  }
}

class _SparkBurstPainter extends CustomPainter {
  final double progress;
  static const List<Color> _colors = [
    Color(0xFFE76B7E),
    Color(0xFFDE9537),
    Color(0xFF6BC0EF),
    Color(0xFF87C572),
  ];

  const _SparkBurstPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseR = size.shortestSide * 0.55;
    final spread = baseR + progress * 16;
    final opacity = (1.0 - progress).clamp(0.0, 1.0);
    final dotR = (2.6 * (1.0 - progress * 0.7)).clamp(0.5, 3.0);

    for (var i = 0; i < 8; i++) {
      final angle = (i * math.pi * 2) / 8;
      final offset = Offset(
        center.dx + math.cos(angle) * spread,
        center.dy + math.sin(angle) * spread,
      );
      canvas.drawCircle(
        offset,
        dotR,
        Paint()..color = _colors[i % _colors.length].withValues(alpha: opacity),
      );
    }
  }

  @override
  bool shouldRepaint(_SparkBurstPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Airy, genuinely translucent frosted dialog — shows the artwork and theme shimmering underneath.
Widget buildOasisDialog(
  BuildContext context, {
  required Widget title,
  required Widget content,
  required List<Widget> actions,
}) {
  final p = context.oasis;
  final fill = p.isDark
      ? p.surface.withValues(alpha: 0.50)
      : Colors.white.withValues(alpha: 0.60);

  return Dialog(
    backgroundColor: Colors.transparent,
    elevation: 0,
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(26),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
          child: Container(
            decoration: BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: p.isDark ? 0.36 : 0.14),
                  blurRadius: 32,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            padding: const EdgeInsets.fromLTRB(24, 22, 24, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DefaultTextStyle(
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                  child: title,
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: DefaultTextStyle(
                    style: OasisText.subtitle.copyWith(
                      color: p.textSecondary,
                      fontSize: 14,
                    ),
                    child: content,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: actions,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Airy translucent frosted bottom sheet — uniform blur with no harsh color bands.
class AppleGlassSheet extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final Color? tintColor;

  const AppleGlassSheet({
    super.key,
    required this.child,
    this.padding,
    this.tintColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final fill = p.isDark
        ? p.surface.withValues(alpha: 0.46)
        : Colors.white.withValues(alpha: 0.58);

    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final resolvedPadding = (padding ?? EdgeInsets.zero)
        .resolve(Directionality.of(context))
        .add(EdgeInsets.only(bottom: bottomInset));

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          decoration: BoxDecoration(
            color: fill,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: resolvedPadding,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.isDark
                      ? Colors.white.withValues(alpha: 0.30)
                      : p.textPrimary.withValues(alpha: 0.20),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

/// Staggered fade + slide entrance animation inspired by Open UI
/// Spotify 2025 Wrapped Top Songs Transitions (1915774054).
/// Respects reduced motion by rendering immediately in its resting state.
class StaggeredReveal extends StatefulWidget {
  final Widget child;
  final int index;
  final Duration baseDelay;
  final Duration duration;
  final double offsetY;

  const StaggeredReveal({
    super.key,
    required this.child,
    this.index = 0,
    this.baseDelay = const Duration(milliseconds: 40),
    this.duration = const Duration(milliseconds: 340),
    this.offsetY = 14,
  });

  @override
  State<StaggeredReveal> createState() => _StaggeredRevealState();
}

class _StaggeredRevealState extends State<StaggeredReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _opacity;
  late final Animation<double> _slide;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    final curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutCubic,
    );
    _opacity = curve;
    _slide = Tween<double>(begin: widget.offsetY, end: 0).animate(curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1.0;
      return;
    }
    final delayMs = (widget.index.clamp(0, 8) * widget.baseDelay.inMilliseconds);
    Future<void>.delayed(Duration(milliseconds: delayMs), () {
      if (mounted) _controller.forward();
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    return AnimatedBuilder(
      animation: _controller,
      builder: (_, child) => Opacity(
        opacity: _opacity.value,
        child: Transform.translate(
          offset: Offset(0, _slide.value),
          child: child,
        ),
      ),
      child: widget.child,
    );
  }
}

/// Tactile horizontal 3D cover carousel inspired by Open UI
/// Retro Music Player iPod Scroll Interaction (1650402480).
/// Centers the active card with flanking perspective tilt and smooth scaling.
/// Drops perspective transforms automatically under reduced motion.
class CoverFlowCarousel extends StatefulWidget {
  final int itemCount;
  final Widget Function(BuildContext context, int index, bool isFocused) itemBuilder;
  final double height;
  final double viewportFraction;
  final int? initialIndex;

  const CoverFlowCarousel({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.height = 240,
    this.viewportFraction = 0.56,
    this.initialIndex,
  });

  @override
  State<CoverFlowCarousel> createState() => _CoverFlowCarouselState();
}

class _CoverFlowCarouselState extends State<CoverFlowCarousel> {
  late PageController _controller;
  late double _page;
  bool _hovered = false;

  int get _resolvedInitialPage {
    if (widget.itemCount <= 0) return 0;
    final desired = widget.initialIndex ?? (widget.itemCount >= 3 ? 2 : 0);
    return desired.clamp(0, widget.itemCount - 1);
  }

  @override
  void initState() {
    super.initState();
    final start = _resolvedInitialPage;
    _page = start.toDouble();
    _controller = PageController(
      initialPage: start,
      viewportFraction: widget.viewportFraction,
    );
    _controller.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_controller.hasClients) return;
    final p = _controller.page ?? _page;
    if ((p - _page).abs() > 0.002) {
      setState(() => _page = p);
    }
  }

  void _nudge(int delta) {
    if (!_controller.hasClients || widget.itemCount <= 0) return;
    final target = (_page.round() + delta).clamp(0, widget.itemCount - 1);
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion) {
      _controller.jumpToPage(target);
    } else {
      _controller.animateToPage(
        target,
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void didUpdateWidget(covariant CoverFlowCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.viewportFraction != widget.viewportFraction) {
      final current = _page.round().clamp(0, (widget.itemCount - 1).clamp(0, 999));
      _controller.removeListener(_onScroll);
      _controller.dispose();
      _page = current.toDouble();
      _controller = PageController(
        initialPage: current,
        viewportFraction: widget.viewportFraction,
      );
      _controller.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onScroll);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final canPrev = _page.round() > 0;
    final canNext = _page.round() < widget.itemCount - 1;

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: SizedBox(
        height: widget.height,
        child: Stack(
          alignment: Alignment.center,
          children: [
            ScrollConfiguration(
              behavior: ScrollConfiguration.of(context).copyWith(
                dragDevices: const {
                  PointerDeviceKind.touch,
                  PointerDeviceKind.mouse,
                  PointerDeviceKind.trackpad,
                },
              ),
              child: PageView.builder(
                controller: _controller,
                itemCount: widget.itemCount,
                physics: const BouncingScrollPhysics(),
                itemBuilder: (context, index) {
                  final delta = index - _page;
                  final dist = delta.abs().clamp(0.0, 2.0);
                  final isFocused = dist < 0.45;
                  final scale = reducedMotion
                      ? 1.0
                      : (1.0 - dist * 0.14).clamp(0.76, 1.0);
                  final opacity = reducedMotion
                      ? 1.0
                      : (1.0 - dist * 0.28).clamp(0.45, 1.0);
                  final angleY = reducedMotion
                      ? 0.0
                      : (delta * 0.28).clamp(-0.55, 0.55);

                  final matrix = Matrix4.identity();
                  if (!reducedMotion) {
                    matrix
                      ..setEntry(3, 2, 0.0014)
                      ..rotateY(angleY)
                      ..multiply(Matrix4.diagonal3Values(scale, scale, 1.0));
                  }

                  return Center(
                    child: Opacity(
                      opacity: opacity,
                      child: Transform(
                        transform: matrix,
                        alignment: Alignment.center,
                        child: widget.itemBuilder(context, index, isFocused),
                      ),
                    ),
                  );
                },
              ),
            ),
            // Subtle prev / next chevron buttons making horizontal scrolling unmistakable
            if (widget.itemCount > 1 && canPrev)
              Positioned(
                left: 12,
                child: AnimatedOpacity(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  opacity: _hovered ? 0.96 : 0.62,
                  child: Material(
                    color: p.surface.withValues(alpha: 0.92),
                    shape: CircleBorder(side: BorderSide(color: p.border)),
                    elevation: 3,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _nudge(-1),
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: Icon(
                          Icons.chevron_left_rounded,
                          color: p.textPrimary,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (widget.itemCount > 1 && canNext)
              Positioned(
                right: 12,
                child: AnimatedOpacity(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  opacity: _hovered ? 0.96 : 0.62,
                  child: Material(
                    color: p.surface.withValues(alpha: 0.92),
                    shape: CircleBorder(side: BorderSide(color: p.border)),
                    elevation: 3,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => _nudge(1),
                      child: SizedBox(
                        width: 36,
                        height: 36,
                        child: Icon(
                          Icons.chevron_right_rounded,
                          color: p.textPrimary,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Smooth sliding pill tab bar with spring settle.
/// Scales responsively so all tabs fit on narrow mobile widths without scrolling.
/// Respects reduced motion by snapping immediately.
class SlidingSegmentBar extends StatelessWidget {
  final List<String> labels;
  final int selectedIndex;
  final ValueChanged<int> onChanged;

  const SlidingSegmentBar({
    super.key,
    required this.labels,
    required this.selectedIndex,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final hasFiniteWidth = constraints.maxWidth.isFinite;
        final innerWidth = hasFiniteWidth
            ? (constraints.maxWidth - 8).clamp(160.0, 460.0)
            : 92.0 * labels.length;
        final tabWidth = innerWidth / labels.length;
        final isCompact = tabWidth < 78;

        return Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: p.surface.withValues(alpha: p.isDark ? 0.68 : 0.78),
            borderRadius: BorderRadius.circular(OasisRadii.pill),
            border: Border.all(
              color: p.isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : p.border,
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(OasisRadii.pill),
            child: SizedBox(
              width: innerWidth,
              height: 34,
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: reducedMotion
                        ? Duration.zero
                        : const Duration(milliseconds: 240),
                    curve: Curves.easeOutQuart,
                    left: selectedIndex.clamp(0, labels.length - 1) * tabWidth,
                    top: 0,
                    bottom: 0,
                    width: tabWidth,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: p.accent,
                        borderRadius: BorderRadius.circular(OasisRadii.pill),
                      ),
                    ),
                  ),
                  Row(
                    children: List.generate(labels.length, (i) {
                      final selected = i == selectedIndex;
                      return SizedBox(
                        width: tabWidth,
                        height: 34,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => onChanged(i),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: reducedMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 180),
                                style: TextStyle(
                                  color:
                                      selected ? p.onAccent : p.textSecondary,
                                  fontSize: isCompact ? 11.5 : 13.0,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: isCompact ? -0.1 : 0,
                                ),
                                child: Text(
                                  labels[i],
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Smoothly fades, slides right, and collapses height before firing [onRemove].
/// Respects reduced motion by removing immediately.
class AnimatedRemovableItem extends StatefulWidget {
  final Widget Function(BuildContext context, VoidCallback triggerRemove)
      builder;
  final VoidCallback onRemove;
  final Duration duration;

  const AnimatedRemovableItem({
    super.key,
    required this.builder,
    required this.onRemove,
    this.duration = const Duration(milliseconds: 260),
  });

  @override
  State<AnimatedRemovableItem> createState() => _AnimatedRemovableItemState();
}

class _AnimatedRemovableItemState extends State<AnimatedRemovableItem>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;
  late final Animation<double> _size;
  bool _removing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: widget.duration);
    _fade = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.72, curve: Curves.easeOutCubic),
      ),
    );
    _slide = Tween<Offset>(
      begin: Offset.zero,
      end: const Offset(0.16, 0.0),
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.8, curve: Curves.easeOutCubic),
      ),
    );
    _size = Tween<double>(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.24, 1.0, curve: Curves.easeInOutCubic),
      ),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _triggerRemove() async {
    if (_removing) return;
    _removing = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      widget.onRemove();
      return;
    }
    await _controller.forward();
    if (!mounted) return;
    widget.onRemove();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      sizeFactor: _size,
      axisAlignment: -1.0,
      child: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: widget.builder(context, _triggerRemove),
        ),
      ),
    );
  }
}
