import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:oasis/theme/oasis_tokens.dart';

/// Airy translucent frosted card letting theme backdrops show softly underneath.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;

  const GlassCard({
    super.key,
    required this.child,
    this.padding,
    this.borderRadius = OasisRadii.lg,
    this.color,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final radius = BorderRadius.circular(borderRadius);
    final fill = color ??
        (p.isDark
            ? p.surface.withValues(alpha: 0.48)
            : Colors.white.withValues(alpha: 0.58));

    final inner =
        padding != null ? Padding(padding: padding!, child: child) : child;

    final box = Container(
      decoration: BoxDecoration(
        borderRadius: radius,
        color: fill,
        border: borderColor != null
            ? Border.all(color: borderColor!, width: 1)
            : null,
      ),
      child: inner,
    );

    return ClipRRect(
      borderRadius: radius,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: onTap == null
            ? box
            : Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: radius,
                  onTap: onTap,
                  child: box,
                ),
              ),
      ),
    );
  }
}
