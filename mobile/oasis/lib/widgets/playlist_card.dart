import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:oasis/models/playlist.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:provider/provider.dart';

/// Shared 2×2 mosaic / single / gradient artwork used on both PlaylistCard and PlaylistScreen.
class PlaylistCollageArtwork extends StatelessWidget {
  final Playlist playlist;
  final List<String> coverUrls;
  final double size;
  final double radius;
  final Color accent;
  final bool isFavorites;

  const PlaylistCollageArtwork({
    super.key,
    required this.playlist,
    required this.coverUrls,
    required this.size,
    required this.radius,
    required this.accent,
    required this.isFavorites,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final resolved = <String>[];
    final seen = <String>{};
    final int? reqWidth = size <= 72 ? 160 : (size <= 179 ? 360 : null);
    if (playlist.coverImage.isNotEmpty) {
      final u = ApiService.resolveCoverUrl(
        playlist.coverImage,
        width: reqWidth,
      );
      if (u.isNotEmpty && seen.add(u)) resolved.add(u);
    }
    final int tileWidth = size <= 110 ? 160 : 360;
    for (final raw in coverUrls) {
      if (raw.isEmpty) continue;
      final u = ApiService.resolveCoverUrl(raw, width: tileWidth);
      if (u.isNotEmpty && seen.add(u)) {
        resolved.add(u);
        if (resolved.length >= 4) break;
      }
    }

    Widget content;
    if (resolved.length >= 4) {
      content = Column(
        children: [
          Expanded(
            child: Row(
              children: [
                Expanded(child: _tile(resolved[0], accent)),
                const SizedBox(width: 1.5),
                Expanded(child: _tile(resolved[1], accent)),
              ],
            ),
          ),
          const SizedBox(height: 1.5),
          Expanded(
            child: Row(
              children: [
                Expanded(child: _tile(resolved[2], accent)),
                const SizedBox(width: 1.5),
                Expanded(child: _tile(resolved[3], accent)),
              ],
            ),
          ),
        ],
      );
    } else if (resolved.length >= 2) {
      content = Row(
        children: [
          Expanded(child: _tile(resolved[0], accent)),
          const SizedBox(width: 1.5),
          Expanded(child: _tile(resolved[1], accent)),
        ],
      );
    } else if (resolved.length == 1 && !isFavorites) {
      content = _tile(resolved.first, accent);
    } else {
      content = _gradientHero(isFavorites, accent, p, size);
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: isFavorites
              ? Colors.white.withValues(alpha: 0.22)
              : p.border,
        ),
        boxShadow: [
          BoxShadow(
            color: (isFavorites ? OasisPalette.favorite : p.shadow)
                .withValues(alpha: isFavorites ? 0.26 : p.shadow.a),
            blurRadius: size > 150 ? 30 : 14,
            offset: Offset(0, size > 150 ? 14 : 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          content,
          // Subtle glass sheen for depth
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: 0.14),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.12),
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(String url, Color fallback) {
    if (url.startsWith('data:image/')) {
      final comma = url.indexOf(',');
      if (comma != -1) {
        try {
          return Image.memory(
            base64Decode(url.substring(comma + 1)),
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
          );
        } catch (_) {}
      }
    }
    return Image.network(
      url,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.medium,
      errorBuilder: (_, __, ___) => Container(
        color: fallback.withValues(alpha: 0.22),
        child: Center(
          child: Icon(Icons.music_note_rounded, color: fallback, size: 22),
        ),
      ),
    );
  }

  Widget _gradientHero(
    bool isFav,
    Color accent,
    OasisPalette p,
    double size,
  ) {
    final iconSize = (size * 0.34).clamp(32.0, 68.0);
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isFav
              ? const [
                  Color(0xFFFF8FAB),
                  Color(0xFFE76B7E),
                  Color(0xFFB54A6A),
                ]
              : [
                  accent.withValues(alpha: p.isDark ? 0.65 : 0.45),
                  Color.lerp(accent, p.background, p.isDark ? 0.55 : 0.68)!,
                ],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -size * 0.12,
            bottom: -size * 0.12,
            child: Container(
              width: size * 0.55,
              height: size * 0.55,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.14),
              ),
            ),
          ),
          Center(
            child: Icon(
              isFav ? Icons.favorite_rounded : Icons.library_music_rounded,
              size: iconSize,
              color: isFav ? Colors.white : p.onAccent.withValues(alpha: 0.92),
            ),
          ),
        ],
      ),
    );
  }
}

class PlaylistCard extends StatefulWidget {
  final Playlist playlist;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool isGrid;

  const PlaylistCard({
    super.key,
    required this.playlist,
    required this.onTap,
    this.onLongPress,
    this.isGrid = false,
  });

  @override
  State<PlaylistCard> createState() => _PlaylistCardState();
}

class _PlaylistCardState extends State<PlaylistCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final isFav = widget.playlist.name == 'Favorites';
    final tracks = player.getTracksForPlaylist(widget.playlist);
    final count = widget.playlist.trackIds.length;
    final accent = isFav ? OasisPalette.favorite : p.accent;
    final covers = tracks.map((t) => t.albumCover).toList();
    final curId = player.currentTrack?.id;
    final isActiveHere = curId != null && tracks.any((t) => t.id == curId);
    final isPlayingHere = isActiveHere && player.isPlaying;

    final card = MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedScale(
        scale: reducedMotion ? 1.0 : (_hovered ? 1.02 : 1.0),
        duration:
            reducedMotion ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOutCubic,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            onLongPress: widget.onLongPress,
            borderRadius: BorderRadius.circular(OasisRadii.lg),
            child: AnimatedContainer(
              duration: reducedMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _hovered
                    ? p.surface
                    : p.surface.withValues(alpha: p.isDark ? 0.45 : 0.60),
                borderRadius: BorderRadius.circular(OasisRadii.lg),
                border: Border.all(
                  color: (isActiveHere || _hovered)
                      ? accent.withValues(alpha: isActiveHere ? 0.65 : 0.40)
                      : p.border,
                ),
                boxShadow: _hovered
                    ? [
                        BoxShadow(
                          color: p.shadow,
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ]
                    : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (_, constraints) {
                        final artSize = constraints.maxWidth;
                        return Stack(
                          fit: StackFit.expand,
                          children: [
                            PlaylistCollageArtwork(
                              playlist: widget.playlist,
                              coverUrls: covers,
                              size: artSize,
                              radius: OasisRadii.md,
                              accent: accent,
                              isFavorites: isFav,
                            ),
                            if (tracks.isNotEmpty)
                              Positioned(
                                right: 8,
                                bottom: 8,
                                child: AnimatedOpacity(
                                  duration: reducedMotion
                                      ? Duration.zero
                                      : const Duration(milliseconds: 160),
                                  opacity:
                                      (_hovered || isActiveHere) ? 1.0 : 0.0,
                                  child: Material(
                                    color: accent,
                                    shape: const CircleBorder(),
                                    elevation: 4,
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () {
                                        if (isPlayingHere) {
                                          player.pause();
                                        } else if (isActiveHere) {
                                          player.resume();
                                        } else {
                                          player.play(
                                            tracks.first,
                                            playlist: tracks,
                                          );
                                        }
                                      },
                                      child: SizedBox(
                                        width: 38,
                                        height: 38,
                                        child: AnimatedSwitcher(
                                          duration:
                                              const Duration(milliseconds: 160),
                                          child: Icon(
                                            isPlayingHere
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            key: ValueKey(isPlayingHere),
                                            color: isFav
                                                ? Colors.white
                                                : p.onAccent,
                                            size: 22,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    widget.playlist.name,
                    style: TextStyle(
                      color: p.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (isFav) ...[
                        const Icon(
                          Icons.favorite_rounded,
                          size: 11,
                          color: OasisPalette.favorite,
                        ),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          '$count ${count == 1 ? 'track' : 'tracks'}',
                          style:
                              OasisText.caption.copyWith(color: p.textTertiary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (widget.isGrid) return card;
    return SizedBox(width: 164, child: card);
  }
}
