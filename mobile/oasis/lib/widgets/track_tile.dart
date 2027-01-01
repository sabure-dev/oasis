import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/theme/oasis_tokens.dart';

class TrackTile extends StatefulWidget {
  final Track track;
  final VoidCallback onTap;
  final bool isPlaying;
  final bool isCurrent;
  final Widget? trailing;
  final String? subtitle;
  final int? trackNumber;

  const TrackTile({
    super.key,
    required this.track,
    required this.onTap,
    this.isPlaying = false,
    this.isCurrent = false,
    this.trailing,
    this.subtitle,
    this.trackNumber,
  });

  @override
  State<TrackTile> createState() => _TrackTileState();
}

class _TrackTileState extends State<TrackTile> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 3.0),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(14),
            hoverColor: p.accent.withValues(alpha: 0.07),
            highlightColor: p.accent.withValues(alpha: 0.12),
            child: AnimatedContainer(
              duration: reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: widget.isCurrent
                    ? p.accent.withValues(alpha: p.isDark ? 0.16 : 0.12)
                    : (_hovered
                        ? p.surface.withValues(alpha: p.isDark ? 0.6 : 0.78)
                        : Colors.transparent),
                border: widget.isCurrent
                    ? Border.all(color: p.accent.withValues(alpha: 0.30))
                    : Border.all(color: Colors.transparent),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    if (widget.trackNumber != null)
                      SizedBox(
                        width: 26,
                        child: widget.isCurrent
                            ? Center(
                                child: widget.isPlaying
                                    ? _PlayingIndicator(color: p.accent)
                                    : Icon(
                                        Icons.pause_rounded,
                                        color: p.accent,
                                        size: 16,
                                      ),
                              )
                            : Text(
                                '${widget.trackNumber}'.padLeft(2, '0'),
                                textAlign: TextAlign.center,
                                style: OasisText.caption.copyWith(
                                  color: p.textTertiary,
                                  fontWeight: FontWeight.w600,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                      ),
                    if (widget.trackNumber != null) const SizedBox(width: 8),
                    AnimatedScale(
                      scale: reducedMotion ? 1.0 : (_hovered ? 1.05 : 1.0),
                      duration: reducedMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 160),
                      child: OasisArtwork(
                        url: widget.track.albumCover,
                        size: 46,
                        radius: 10,
                        fallbackColor: p.accent,
                        overlay: widget.isCurrent
                            ? ColoredBox(
                                color: Colors.black.withValues(alpha: 0.42),
                                child: Center(
                                  child: widget.isPlaying
                                      ? const _PlayingIndicator(
                                          color: Colors.white,
                                        )
                                      : const Icon(
                                          Icons.pause_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                ),
                              )
                            : null,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.track.title,
                            style: TextStyle(
                              color: widget.isCurrent
                                  ? p.accent
                                  : p.textPrimary,
                              fontWeight: widget.isCurrent
                                  ? FontWeight.w700
                                  : FontWeight.w600,
                              fontSize: 14.5,
                              letterSpacing: -0.15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 2.5),
                          Text(
                            widget.subtitle ?? widget.track.artist,
                            style: OasisText.subtitle.copyWith(
                              fontSize: 12.5,
                              color: p.textSecondary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    widget.trailing ??
                        Text(
                          widget.track.formattedDuration,
                          style: OasisText.caption.copyWith(
                            color: p.textTertiary,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayingIndicator extends StatefulWidget {
  final Color color;

  const _PlayingIndicator({required this.color});

  @override
  State<_PlayingIndicator> createState() => _PlayingIndicatorState();
}

class _PlayingIndicatorState extends State<_PlayingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 680),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (reducedMotion) {
      return Icon(Icons.graphic_eq_rounded, color: widget.color, size: 18);
    }
    return SizedBox(
      width: 20,
      height: 14,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (_, __) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(3, (i) {
              final wave =
                  (math.sin((_controller.value * math.pi * 2) + i * 1.4) + 1) /
                      2;
              final h = 4.0 + wave * 10.0;
              return Container(
                width: 3,
                height: h,
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(2),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
