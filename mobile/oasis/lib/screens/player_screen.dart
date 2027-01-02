import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/providers/theme_provider.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/equalizer_sheet.dart';
import 'package:oasis/widgets/lyrics_view.dart';
import 'package:oasis/widgets/similar_tracks_sheet.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:provider/provider.dart';

String _formatTrackDuration(Duration duration) {
  String twoDigits(int n) => n.toString().padLeft(2, '0');
  final hours = duration.inHours;
  final minutes = twoDigits(duration.inMinutes.remainder(60));
  final seconds = twoDigits(duration.inSeconds.remainder(60));
  return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
}

// --- MINI PLAYER ---
class PlayerScreen extends StatefulWidget {
  static ValueChanged<String>? onSearchArtist;

  const PlayerScreen({super.key});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen> {
  double _dragX = 0.0;
  bool _dragging = false;
  bool _scrubbing = false;

  void _handleSwipeEnd(DragEndDetails details, PlayerProvider player) {
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragX < -58 || velocity < -380) {
      HapticFeedback.lightImpact();
      player.playNext();
    } else if (_dragX > 58 || velocity > 380) {
      HapticFeedback.lightImpact();
      player.playPrevious();
    }
    setState(() {
      _dragging = false;
      _dragX = 0.0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Consumer<PlayerProvider>(
      builder: (context, playerProvider, _) {
        final track = playerProvider.currentTrack;
        if (track == null) return const SizedBox.shrink();

        final p = context.oasis;
        final resolvedCover = ApiService.resolveCoverUrl(
          track.albumCover,
          width: 160,
        );
        final swipeFraction = (_dragX / 90.0).clamp(-1.0, 1.0);
        final swipeOpacity = (1.0 - swipeFraction.abs() * 0.35).clamp(0.55, 1.0);

        return Semantics(
          button: true,
          label:
              'Now playing: ${track.title} by ${track.artist}. Tap to open player, swipe left or right to skip track.',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(OasisRadii.lg),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: _scrubbing
                    ? null
                    : (_) => setState(() => _dragging = true),
                onHorizontalDragUpdate: _scrubbing
                    ? null
                    : (details) {
                        setState(() {
                          _dragX = (_dragX + details.delta.dx).clamp(-96.0, 96.0);
                        });
                      },
                onHorizontalDragEnd: _scrubbing
                    ? null
                    : (details) => _handleSwipeEnd(details, playerProvider),
                onHorizontalDragCancel: () => setState(() {
                  _dragging = false;
                  _dragX = 0.0;
                }),
                child: Material(
                  color: p.surface.withValues(alpha: 0.94),
                  child: InkWell(
                    onTap: () => Navigator.of(context).push(
                      FullScreenPlayer.route(),
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(OasisRadii.lg),
                        border: Border.all(color: p.border),
                        boxShadow: [
                          BoxShadow(
                            color: p.shadow,
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.fromLTRB(10, 8, 8, 2),
                      child: Stack(
                        children: [
                          // Subtle swipe direction hints (Apple Music / Spotify gesture cue)
                          if (_dragX.abs() > 14)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Align(
                                  alignment: _dragX < 0
                                      ? Alignment.centerRight
                                      : Alignment.centerLeft,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Opacity(
                                      opacity: swipeFraction.abs(),
                                      child: Icon(
                                        _dragX < 0
                                            ? Icons.skip_next_rounded
                                            : Icons.skip_previous_rounded,
                                        color: p.accent,
                                        size: 26,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedContainer(
                                duration: (_dragging || reducedMotion)
                                    ? Duration.zero
                                    : const Duration(milliseconds: 220),
                                curve: Curves.easeOutBack,
                                transform:
                                    Matrix4.translationValues(_dragX * 0.65, 0, 0),
                                child: AnimatedOpacity(
                                  duration: (_dragging || reducedMotion)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 160),
                                  opacity: swipeOpacity,
                                  child: Row(
                                    children: [
                                      OasisArtwork(
                                        url: resolvedCover,
                                        size: 46,
                                        radius: OasisRadii.sm,
                                        fallbackColor: p.accent,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              track.title,
                                              style: TextStyle(
                                                color: p.textPrimary,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 14,
                                                letterSpacing: -0.15,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              playerProvider.lastError ??
                                                  track.artist,
                                              style: TextStyle(
                                                color:
                                                    playerProvider.lastError !=
                                                            null
                                                        ? OasisPalette.danger
                                                        : p.textSecondary,
                                                fontSize: 12,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          _FavoriteButton(track: track),
                                          if (playerProvider.isBuffering)
                                            Padding(
                                              padding: const EdgeInsets.all(10),
                                              child: SizedBox(
                                                width: 20,
                                                height: 20,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: p.accent,
                                                ),
                                              ),
                                            )
                                          else
                                            IconButton(
                                              tooltip: playerProvider.isPlaying
                                                  ? 'Pause'
                                                  : 'Play',
                                              style: IconButton.styleFrom(
                                                backgroundColor: p.accent,
                                                foregroundColor: p.onAccent,
                                              ),
                                              icon: AnimatedSwitcher(
                                                duration: reducedMotion
                                                    ? Duration.zero
                                                    : const Duration(
                                                        milliseconds: 180,
                                                      ),
                                                transitionBuilder:
                                                    (child, anim) =>
                                                        ScaleTransition(
                                                  scale: anim,
                                                  child: FadeTransition(
                                                    opacity: anim,
                                                    child: child,
                                                  ),
                                                ),
                                                child: Icon(
                                                  playerProvider.isPlaying
                                                      ? Icons.pause_rounded
                                                      : Icons
                                                          .play_arrow_rounded,
                                                  key: ValueKey(
                                                    playerProvider.isPlaying,
                                                  ),
                                                  size: 22,
                                                ),
                                              ),
                                              onPressed: () =>
                                                  playerProvider.isPlaying
                                                      ? playerProvider.pause()
                                                      : playerProvider.resume(),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              _MiniProgressBar(
                                playerProvider: playerProvider,
                                accent: p.accent,
                                onScrubbingChanged: (v) {
                                  if (_scrubbing != v) {
                                    setState(() => _scrubbing = v);
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MiniProgressBar extends StatefulWidget {
  final PlayerProvider playerProvider;
  final Color accent;
  final ValueChanged<bool>? onScrubbingChanged;

  const _MiniProgressBar({
    required this.playerProvider,
    required this.accent,
    this.onScrubbingChanged,
  });

  @override
  State<_MiniProgressBar> createState() => _MiniProgressBarState();
}

class _MiniProgressBarState extends State<_MiniProgressBar> {
  double? _previewFraction;

  void _updateFromLocalX(double dx, double width) {
    if (width <= 0) return;
    setState(() {
      _previewFraction = (dx / width).clamp(0.0, 1.0);
    });
  }

  void _commitSeek(Duration dur) {
    final frac = _previewFraction;
    setState(() => _previewFraction = null);
    widget.onScrubbingChanged?.call(false);
    if (frac != null && dur.inMilliseconds > 0) {
      final target = Duration(
        milliseconds: (dur.inMilliseconds * frac).round(),
      );
      widget.playerProvider.seek(target);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return StreamBuilder<Duration>(
      stream: widget.playerProvider.positionStream,
      initialData: widget.playerProvider.currentPosition,
      builder: (context, posSnap) {
        return StreamBuilder<Duration>(
          stream: widget.playerProvider.durationStream,
          initialData: widget.playerProvider.totalDuration,
          builder: (context, durSnap) {
            final pos = posSnap.data ?? Duration.zero;
            final dur = durSnap.data ?? Duration.zero;
            final liveProgress = dur.inMilliseconds > 0
                ? (pos.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0)
                : 0.0;
            final scrubbing = _previewFraction != null;
            final displayProgress = _previewFraction ?? liveProgress;
            final previewDur = Duration(
              milliseconds: (dur.inMilliseconds * displayProgress).round(),
            );

            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: dur.inMilliseconds <= 0
                      ? null
                      : (details) {
                          final frac =
                              (details.localPosition.dx / width).clamp(0.0, 1.0);
                          widget.playerProvider.seek(
                            Duration(
                              milliseconds: (dur.inMilliseconds * frac).round(),
                            ),
                          );
                        },
                  onHorizontalDragStart: dur.inMilliseconds <= 0
                      ? null
                      : (details) {
                          widget.onScrubbingChanged?.call(true);
                          _updateFromLocalX(details.localPosition.dx, width);
                        },
                  onHorizontalDragUpdate: dur.inMilliseconds <= 0
                      ? null
                      : (details) =>
                          _updateFromLocalX(details.localPosition.dx, width),
                  onHorizontalDragEnd: (_) => _commitSeek(dur),
                  onHorizontalDragCancel: () {
                    setState(() => _previewFraction = null);
                    widget.onScrubbingChanged?.call(false);
                  },
                  child: SizedBox(
                    height: 16,
                    child: Stack(
                      clipBehavior: Clip.none,
                      alignment: Alignment.center,
                      children: [
                        if (scrubbing)
                          Positioned(
                            bottom: 18,
                            left: (width * displayProgress - 24)
                                .clamp(0.0, (width - 48).clamp(0.0, width)),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: p.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: p.border),
                                boxShadow: [
                                  BoxShadow(
                                    color: p.shadow,
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Text(
                                _formatTrackDuration(previewDur),
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        AnimatedContainer(
                          duration: reducedMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 140),
                          height: scrubbing ? 5.5 : 3.0,
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: p.border,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          alignment: Alignment.centerLeft,
                          child: FractionallySizedBox(
                            widthFactor: displayProgress,
                            child: Container(
                              decoration: BoxDecoration(
                                color: widget.accent,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                        ),
                        if (scrubbing)
                          Positioned(
                            left: (width * displayProgress - 6)
                                .clamp(0.0, (width - 12).clamp(0.0, width)),
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: widget.accent,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: widget.accent.withValues(alpha: 0.4),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Double-tap heart burst overlay for full-screen player artwork.
class _DoubleTapHeartBurst extends StatefulWidget {
  final Widget child;
  final VoidCallback onDoubleTap;
  final bool isFavorite;

  const _DoubleTapHeartBurst({
    required this.child,
    required this.onDoubleTap,
    required this.isFavorite,
  });

  @override
  State<_DoubleTapHeartBurst> createState() => _DoubleTapHeartBurstState();
}

class _DoubleTapHeartBurstState extends State<_DoubleTapHeartBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;
  bool _showFilled = true;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    );
    _scale = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 0.45, end: 1.18)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 50,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.18, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 50,
      ),
    ]).animate(_ctrl);
    _opacity = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 22),
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 36),
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.0)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 42,
      ),
    ]).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _trigger() {
    _showFilled = !widget.isFavorite;
    HapticFeedback.lightImpact();
    widget.onDoubleTap();
    if (MediaQuery.disableAnimationsOf(context)) return;
    _ctrl.forward(from: 0.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: _trigger,
      child: Stack(
        alignment: Alignment.center,
        children: [
          widget.child,
          IgnorePointer(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (_, __) {
                if (_ctrl.value == 0.0 || _ctrl.value == 1.0) {
                  return const SizedBox.shrink();
                }
                return Opacity(
                  opacity: _opacity.value,
                  child: Transform.scale(
                    scale: _scale.value,
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withValues(alpha: 0.34),
                      ),
                      child: Icon(
                        _showFilled
                            ? Icons.favorite_rounded
                            : Icons.heart_broken_rounded,
                        color: _showFilled
                            ? OasisPalette.favorite
                            : Colors.white70,
                        size: 56,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// --- FULL SCREEN PLAYER ---
class FullScreenPlayer extends StatefulWidget {
  const FullScreenPlayer({super.key});

  /// Smooth bottom-slide transition: glides up from bottom on open and back down on close.
  static Route<void> route() {
    return PageRouteBuilder<void>(
      opaque: false,
      barrierColor: Colors.black.withValues(alpha: 0.32),
      transitionDuration: const Duration(milliseconds: 340),
      reverseTransitionDuration: const Duration(milliseconds: 280),
      pageBuilder: (_, __, ___) => const FullScreenPlayer(),
      transitionsBuilder: (context, animation, _, child) {
        if (MediaQuery.disableAnimationsOf(context)) return child;
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    );
  }

  @override
  State<FullScreenPlayer> createState() => _FullScreenPlayerState();
}

class _FullScreenPlayerState extends State<FullScreenPlayer> {
  bool _isScrubbing = false;
  bool _showInlineQueue = false;
  bool _showLyrics = false;
  int _desktopRightTab = 0; // 0 = Lyrics, 1 = Up Next
  double _desktopLyricsFontScale = 1.0;
  int _desktopLyricsRefreshSignal = 0;
  double _dragOffsetY = 0.0;
  bool _isDraggingDismiss = false;

  void _cycleDesktopLyricsFontScale() {
    setState(() {
      if (_desktopLyricsFontScale < 1.1) {
        _desktopLyricsFontScale = 1.18;
      } else if (_desktopLyricsFontScale < 1.25) {
        _desktopLyricsFontScale = 0.88;
      } else {
        _desktopLyricsFontScale = 1.0;
      }
    });
  }

  String _audioQualityLabel(Track track) {
    final name = (track.filename ?? '').toLowerCase();
    final isUpload = track.id.startsWith('upload:');
    if (name.endsWith('.flac') || name.endsWith('.wav')) {
      return isUpload ? 'LOSSLESS · LOCAL' : 'LOSSLESS · ARCHIVE';
    }
    if (isUpload) return 'LOCAL · UPLOAD';
    return 'ARCHIVE · MP3';
  }

  void _setScrubbing(bool value) {
    if (_isScrubbing == value) return;
    setState(() => _isScrubbing = value);
  }

  void _onDismissDragUpdate(DragUpdateDetails details) {
    final next = (_dragOffsetY + details.delta.dy).clamp(0.0, 420.0);
    setState(() {
      _isDraggingDismiss = true;
      _dragOffsetY = next;
    });
  }

  void _onDismissDragEnd(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0.0;
    if (_dragOffsetY > 110 || velocity > 600) {
      if (Navigator.canPop(context)) {
        Navigator.pop(context);
        return;
      }
    }
    setState(() {
      _isDraggingDismiss = false;
      _dragOffsetY = 0.0;
    });
  }

  void _onDismissDragCancel() {
    setState(() {
      _isDraggingDismiss = false;
      _dragOffsetY = 0.0;
    });
  }

  void _showPlaybackSpeedSheet(BuildContext context, PlayerProvider player) {
    final startRate = player.playbackRate;
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => _PlaybackSpeedSheet(
        initialRate: startRate,
        onChanged: (r) => player.setPlaybackRate(r),
        onCancel: () {
          player.setPlaybackRate(startRate);
          Navigator.pop(ctx);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final fadeDuration =
        reducedMotion ? Duration.zero : const Duration(milliseconds: 220);
    final dismissDuration = (_isDraggingDismiss || reducedMotion)
        ? Duration.zero
        : const Duration(milliseconds: 260);
    final dragProgress = (_dragOffsetY / 360.0).clamp(0.0, 1.0);
    final sheetScale = reducedMotion ? 1.0 : (1.0 - dragProgress * 0.06);
    final sheetRadius = dragProgress * 28.0;

    return Consumer2<PlayerProvider, ThemeProvider>(
      builder: (context, player, theme, _) {
        final track = player.currentTrack;
        if (track == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted && Navigator.canPop(context)) {
              Navigator.pop(context);
            }
          });
          return const SizedBox.shrink();
        }

        final isDownloaded = track.localPath != null;
        final isDownloading = player.isDownloading(track.id);
        final progress = player.downloadProgress(track.id);
        final accentColor = theme.currentTheme.startColor;
        final resolvedCover = ApiService.resolveCoverUrl(track.albumCover);
        final backdropCover = ApiService.resolveCoverUrl(
          track.albumCover,
          width: 160,
        );
        final rateModified = (player.playbackRate - 1.0).abs() > 0.01;
        final rateLabel = _formatPlaybackRate(player.playbackRate);

        return Scaffold(
          backgroundColor: Colors.black.withValues(
            alpha: (1.0 - dragProgress * 0.55).clamp(0.35, 1.0),
          ),
          body: AnimatedContainer(
            duration: dismissDuration,
            curve: Curves.easeOutCubic,
            transform: Matrix4.translationValues(0, _dragOffsetY, 0)
              ..multiply(Matrix4.diagonal3Values(sheetScale, sheetScale, 1.0)),
            transformAlignment: Alignment.center,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(sheetRadius),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): () {
                    if (_isScrubbing) return;
                    if (Navigator.canPop(context)) Navigator.pop(context);
                  },
                },
                child: Container(
                  color: const Color(0xFF14111A),
                  child: Stack(
                    children: [
                      // Living Apple Music-style multi-color animated aurora backdrop
                      Positioned.fill(
                        child: _DynamicBackground(
                          imageUrl: backdropCover,
                          fallbackColor: accentColor,
                          isPlaying: player.isPlaying,
                          reducedMotion: reducedMotion,
                          motionSpeed: theme.playerMotionSpeed,
                          glowIntensity: theme.playerGlowIntensity,
                        ),
                      ),
                      // Subtle blurred artwork texture layered lightly so shifting aurora pops
                      Positioned.fill(
                        child: IgnorePointer(
                          child: AnimatedOpacity(
                            duration: fadeDuration,
                            opacity: _isScrubbing
                                ? 0.12
                                : (player.isPlaying ? 0.26 : 0.20),
                            child: backdropCover.isNotEmpty
                                ? ClipRect(
                                    child: Transform.scale(
                                      scale: 1.24,
                                      child: ColorFiltered(
                                        colorFilter: const ColorFilter.matrix(
                                          <double>[
                                            1.28, -0.14, -0.14, 0, 0,
                                            -0.14, 1.28, -0.14, 0, 0,
                                            -0.14, -0.14, 1.28, 0, 0,
                                            0, 0, 0, 1, 0,
                                          ],
                                        ),
                                        child: ImageFiltered(
                                          imageFilter: ImageFilter.blur(
                                            sigmaX: 54,
                                            sigmaY: 54,
                                          ),
                                          child: Image.network(
                                            backdropCover,
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) =>
                                                const SizedBox.shrink(),
                                          ),
                                        ),
                                      ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ),
                      ),
                      // Soft ambient scrim so vivid colors breathe while white lyrics stay crisp
                      const Positioned.fill(
                        child: IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  Color(0x1808080A),
                                  Color(0x0E08080A),
                                  Color(0x2E08080A),
                                  Color(0x5208080A),
                                ],
                                stops: [0.0, 0.36, 0.72, 1.0],
                              ),
                            ),
                          ),
                        ),
                      ),
                      // SoundCloud 1365151233 focus veil while scrubbing
                      IgnorePointer(
                        child: AnimatedOpacity(
                          duration: fadeDuration,
                          curve: Curves.easeOutCubic,
                          opacity: _isScrubbing ? 0.68 : 0.0,
                          child: Container(color: Colors.black),
                        ),
                      ),
                      SafeArea(
                        child: LayoutBuilder(
                          builder: (context, viewport) {
                            if (viewport.maxWidth >= 900) {
                              return _buildDesktopCinemaStage(
                                context,
                                player: player,
                                track: track,
                                resolvedCover: resolvedCover,
                                backdropCover: backdropCover,
                                accentColor: accentColor,
                                motionSpeed: theme.playerMotionSpeed,
                                glowIntensity: theme.playerGlowIntensity,
                                fadeDuration: fadeDuration,
                                reducedMotion: reducedMotion,
                                isDownloaded: isDownloaded,
                                isDownloading: isDownloading,
                                progress: progress,
                                rateLabel: rateLabel,
                                rateModified: rateModified,
                              );
                            }
                            return Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 520),
                                child: Stack(
                              children: [
                                Column(
                                  children: [
                                // Interactive pull-to-dismiss header & grab handle
                                IgnorePointer(
                                  ignoring: _isScrubbing,
                                  child: AnimatedOpacity(
                                    duration: fadeDuration,
                                    opacity: _isScrubbing ? 0.08 : 1.0,
                                    child: GestureDetector(
                                      key: const Key('player_dismiss_handle'),
                                      behavior: HitTestBehavior.opaque,
                                      onVerticalDragUpdate:
                                          _onDismissDragUpdate,
                                      onVerticalDragEnd: _onDismissDragEnd,
                                      onVerticalDragCancel:
                                          _onDismissDragCancel,
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          8,
                                          6,
                                          8,
                                          0,
                                        ),
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            Align(
                                              alignment: Alignment.centerLeft,
                                              child: IconButton(
                                                tooltip: 'Close player',
                                                icon: const Icon(
                                                  Icons
                                                      .keyboard_arrow_down_rounded,
                                                  color: Colors.white,
                                                  size: 32,
                                                ),
                                                onPressed: () =>
                                                    Navigator.pop(context),
                                              ),
                                            ),
                                            Semantics(
                                              button: true,
                                              label:
                                                  'Drag down or tap to close player',
                                              child: GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: () =>
                                                    Navigator.pop(context),
                                                child: Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 24,
                                                    vertical: 14,
                                                  ),
                                                  child: AnimatedContainer(
                                                    duration: fadeDuration,
                                                    width: _isDraggingDismiss
                                                        ? 50
                                                        : 40,
                                                    height: 4.5,
                                                    decoration: BoxDecoration(
                                                      color: _isDraggingDismiss
                                                          ? Colors.white70
                                                          : Colors.white38,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        3,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                            Align(
                                              alignment: Alignment.centerRight,
                                              child: IconButton(
                                                tooltip: 'Track options',
                                                icon: const Icon(
                                                  Icons.more_horiz_rounded,
                                                  color: Colors.white,
                                                  size: 24,
                                                ),
                                                onPressed: () =>
                                                    _showTrackOptionsSheet(
                                                  context,
                                                  player,
                                                  track,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                // Center stage morphs between floating artwork & Apple Music inline queue (1136715592)
                                Expanded(
                                  child: AnimatedSwitcher(
                                    duration: reducedMotion
                                        ? Duration.zero
                                        : const Duration(milliseconds: 340),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    transitionBuilder: (child, anim) {
                                      if (reducedMotion) return child;
                                      return FadeTransition(
                                        opacity: anim,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: const Offset(0, 0.06),
                                            end: Offset.zero,
                                          ).animate(anim),
                                          child: child,
                                        ),
                                      );
                                    },
                                    child: _showInlineQueue
                                        ? _InlineQueuePanel(
                                            key: const ValueKey('inline_queue'),
                                            player: player,
                                            track: track,
                                            resolvedCover: resolvedCover,
                                            accentColor: accentColor,
                                            onCollapse: () => setState(
                                              () => _showInlineQueue = false,
                                            ),
                                          )
                                        : _showLyrics
                                            ? Padding(
                                                key: const ValueKey(
                                                  'lyrics_panel',
                                                ),
                                                padding: EdgeInsets.symmetric(
                                                  horizontal:
                                                      MediaQuery.sizeOf(context)
                                                                  .width >=
                                                              920
                                                          ? 44
                                                          : 18,
                                                  vertical: 8,
                                                ),
                                                child: LayoutBuilder(
                                                  builder: (context, c) {
                                                    if (c.maxWidth >= 780) {
                                                      return Row(
                                                        children: [
                                                          Expanded(
                                                            flex: 5,
                                                            child: Center(
                                                              child: ConstrainedBox(
                                                                constraints:
                                                                    const BoxConstraints(
                                                                  maxWidth: 340,
                                                                  maxHeight:
                                                                      340,
                                                                ),
                                                                child: AspectRatio(
                                                                  aspectRatio:
                                                                      1,
                                                                  child: ClipRRect(
                                                                    borderRadius:
                                                                        BorderRadius
                                                                            .circular(
                                                                      22,
                                                                    ),
                                                                    child:
                                                                        OasisArtwork(
                                                                      url:
                                                                          resolvedCover,
                                                                      size: 340,
                                                                      radius:
                                                                          22,
                                                                      fallbackColor:
                                                                          accentColor,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 28,
                                                          ),
                                                          Expanded(
                                                            flex: 6,
                                                            child: LyricsView(
                                                              track: track,
                                                              player: player,
                                                              accentColor:
                                                                  accentColor,
                                                              onClose: () =>
                                                                  setState(
                                                                () =>
                                                                    _showLyrics =
                                                                        false,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      );
                                                    }
                                                    return LyricsView(
                                                      track: track,
                                                      player: player,
                                                      accentColor: accentColor,
                                                      compact: true,
                                                      onClose: () => setState(
                                                        () =>
                                                            _showLyrics = false,
                                                      ),
                                                    );
                                                  },
                                                ),
                                              )
                                            : Padding(
                                            key: const ValueKey('hero_artwork'),
                                            padding: const EdgeInsets.fromLTRB(
                                              24,
                                              12,
                                              24,
                                              16,
                                            ),
                                            child: Align(
                                              alignment:
                                                  const Alignment(0, 0.35),
                                              child: GestureDetector(
                                                onVerticalDragUpdate:
                                                    _onDismissDragUpdate,
                                                onVerticalDragEnd:
                                                    _onDismissDragEnd,
                                                onVerticalDragCancel:
                                                    _onDismissDragCancel,
                                                child: AnimatedOpacity(
                                                  duration: fadeDuration,
                                                  opacity:
                                                      _isScrubbing ? 0.25 : 1.0,
                                                  child: Stack(
                                                    alignment: Alignment.center,
                                                    clipBehavior: Clip.none,
                                                    children: [
                                                      // Living artwork-matched backlight glow right behind cover
                                                      _ArtworkBacklightGlow(
                                                        coverUrl: backdropCover,
                                                        size: 320,
                                                        fallbackColor:
                                                            accentColor,
                                                        isPlaying:
                                                            player.isPlaying,
                                                        reducedMotion:
                                                            reducedMotion,
                                                        motionSpeed: theme
                                                            .playerMotionSpeed,
                                                        glowIntensity: theme
                                                            .playerGlowIntensity,
                                                      ),
                                                      AnimatedScale(
                                                        key: const Key(
                                                          'player_artwork_float',
                                                        ),
                                                        scale: reducedMotion
                                                            ? 1.0
                                                            : (player.isPlaying
                                                                ? 1.0
                                                                : 0.90),
                                                        duration: reducedMotion
                                                            ? Duration.zero
                                                            : const Duration(
                                                                milliseconds:
                                                                    380,
                                                              ),
                                                        curve: player.isPlaying
                                                            ? Curves.easeOutBack
                                                            : Curves
                                                                .easeOutCubic,
                                                        child:
                                                            AnimatedContainer(
                                                          duration: reducedMotion
                                                              ? Duration.zero
                                                              : const Duration(
                                                                  milliseconds:
                                                                      340,
                                                                ),
                                                          curve: Curves
                                                              .easeOutCubic,
                                                          constraints:
                                                              const BoxConstraints(
                                                            maxWidth: 400,
                                                            maxHeight: 400,
                                                          ),
                                                          decoration:
                                                              BoxDecoration(
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                              22,
                                                            ),
                                                            boxShadow: [
                                                              BoxShadow(
                                                                color: Colors
                                                                    .black
                                                                    .withValues(
                                                                  alpha: player
                                                                          .isPlaying
                                                                      ? 0.56
                                                                      : 0.28,
                                                                ),
                                                                blurRadius: player
                                                                        .isPlaying
                                                                    ? 38
                                                                    : 14,
                                                                spreadRadius: player
                                                                        .isPlaying
                                                                    ? 2
                                                                    : -4,
                                                                offset: Offset(
                                                                  0,
                                                                  player.isPlaying
                                                                      ? 22
                                                                      : 8,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                          child: AspectRatio(
                                                            aspectRatio: 1,
                                                            child: ClipRRect(
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                22,
                                                              ),
                                                              child:
                                                                  _DoubleTapHeartBurst(
                                                                isFavorite: player
                                                                    .isFavorite(
                                                                      track,
                                                                    ),
                                                                onDoubleTap: () =>
                                                                    player
                                                                        .toggleFavorite(
                                                                  track,
                                                                ),
                                                                child:
                                                                    OasisArtwork(
                                                                  url:
                                                                      resolvedCover,
                                                                  size: 400,
                                                                  radius: 22,
                                                                  fallbackColor:
                                                                      accentColor,
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                                // Metadata + Audio Quality Badge + Favorite (hidden while inline queue shows mini header)
                                if (!_showInlineQueue)
                                  IgnorePointer(
                                    ignoring: _isScrubbing,
                                    child: AnimatedOpacity(
                                      duration: fadeDuration,
                                      opacity: _isScrubbing ? 0.16 : 1.0,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 24.0,
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    track.title,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 23,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      letterSpacing: -0.45,
                                                      height: 1.15,
                                                    ),
                                                    maxLines: 2,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  const SizedBox(height: 5),
                                                  Wrap(
                                                    spacing: 8,
                                                    runSpacing: 4,
                                                    crossAxisAlignment:
                                                        WrapCrossAlignment
                                                            .center,
                                                    children: [
                                                      GestureDetector(
                                                        onTap: () {
                                                          final cb = PlayerScreen
                                                              .onSearchArtist;
                                                          if (cb != null &&
                                                              track.artist
                                                                  .trim()
                                                                  .isNotEmpty) {
                                                            Navigator.pop(
                                                              context,
                                                            );
                                                            cb(track.artist);
                                                          }
                                                        },
                                                        child: MouseRegion(
                                                          cursor: SystemMouseCursors
                                                              .click,
                                                          child: Text(
                                                            track.artist,
                                                            style:
                                                                const TextStyle(
                                                              color: Colors
                                                                  .white70,
                                                              fontSize: 16,
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w500,
                                                              decoration:
                                                                  TextDecoration
                                                                      .none,
                                                            ),
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                          ),
                                                        ),
                                                      ),
                                                      Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 7,
                                                          vertical: 2.5,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: Colors.white
                                                              .withValues(
                                                            alpha: 0.12,
                                                          ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(6),
                                                          border: Border.all(
                                                            color: Colors.white
                                                                .withValues(
                                                              alpha: 0.18,
                                                            ),
                                                          ),
                                                        ),
                                                        child: Row(
                                                          mainAxisSize:
                                                              MainAxisSize.min,
                                                          children: [
                                                            const Icon(
                                                              Icons
                                                                  .graphic_eq_rounded,
                                                              color: Colors
                                                                  .white70,
                                                              size: 11,
                                                            ),
                                                            const SizedBox(
                                                              width: 3,
                                                            ),
                                                            Text(
                                                              _audioQualityLabel(
                                                                track,
                                                              ),
                                                              style:
                                                                  const TextStyle(
                                                                color: Colors
                                                                    .white70,
                                                                fontSize: 9.5,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                letterSpacing:
                                                                    0.5,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                  if (player.lastError !=
                                                      null) ...[
                                                    const SizedBox(height: 6),
                                                    Text(
                                                      player.lastError!,
                                                      style: const TextStyle(
                                                        color:
                                                            OasisPalette.danger,
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            AnimatedFavoriteButton(
                                              isFavorite:
                                                  player.isFavorite(track),
                                              onPressed: () =>
                                                  player.toggleFavorite(track),
                                              circularSurface: true,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 8),
                                // Anchored timeline (SoundCloud 1365151233)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 24,
                                  ),
                                  child: StreamBuilder<Duration>(
                                    stream: player.positionStream,
                                    initialData: player.currentPosition,
                                    builder: (context, posSnap) {
                                      return StreamBuilder<Duration>(
                                        stream: player.durationStream,
                                        initialData: player.totalDuration,
                                        builder: (context, durSnap) {
                                          return ScrubFocusTimeline(
                                            position:
                                                posSnap.data ?? Duration.zero,
                                            duration:
                                                durSnap.data ?? Duration.zero,
                                            onSeekCommit: player.seek,
                                            onScrubbingChanged: _setScrubbing,
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                                const SizedBox(height: 10),
                                // Transport controls (symmetric 5-button row)
                                IgnorePointer(
                                  ignoring: _isScrubbing,
                                  child: AnimatedOpacity(
                                    duration: fadeDuration,
                                    opacity: _isScrubbing ? 0.14 : 1.0,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          IconButton(
                                            tooltip: player.isShuffle
                                                ? 'Shuffle on'
                                                : 'Shuffle off',
                                            icon: Icon(
                                              Icons.shuffle_rounded,
                                              color: player.isShuffle
                                                  ? accentColor
                                                  : Colors.white54,
                                              size: 24,
                                            ),
                                            onPressed: player.toggleShuffle,
                                          ),
                                          IconButton(
                                            tooltip: 'Previous track',
                                            iconSize: 40,
                                            icon: const Icon(
                                              Icons.skip_previous_rounded,
                                              color: Colors.white,
                                            ),
                                            onPressed: player.playPrevious,
                                          ),
                                          AnimatedMorphPlayPauseButton(
                                            isPlaying: player.isPlaying,
                                            isBuffering: player.isBuffering,
                                            onPressed: () => player.isPlaying
                                                ? player.pause()
                                                : player.resume(),
                                          ),
                                          IconButton(
                                            tooltip: 'Next track',
                                            iconSize: 40,
                                            icon: const Icon(
                                              Icons.skip_next_rounded,
                                              color: Colors.white,
                                            ),
                                            onPressed: () => player.playNext(),
                                          ),
                                          IconButton(
                                            tooltip:
                                                'Repeat: ${player.loopMode.name}',
                                            icon: Icon(
                                              player.loopMode == LoopMode.one
                                                  ? Icons.repeat_one_rounded
                                                  : Icons.repeat_rounded,
                                              color:
                                                  player.loopMode == LoopMode.off
                                                      ? Colors.white54
                                                      : accentColor,
                                              size: 24,
                                            ),
                                            onPressed: player.cycleLoopMode,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                // Clean bottom row: Lyrics, Download, Add to playlist, Queue
                                IgnorePointer(
                                  ignoring: _isScrubbing,
                                  child: AnimatedOpacity(
                                    duration: fadeDuration,
                                    opacity: _isScrubbing ? 0.12 : 1.0,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 28.0,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          IconButton(
                                            tooltip: _showLyrics
                                                ? 'Hide lyrics'
                                                : 'Show lyrics',
                                            icon: Icon(
                                              Icons.lyrics_rounded,
                                              color: _showLyrics
                                                  ? accentColor
                                                  : Colors.white70,
                                              size: 23,
                                            ),
                                            onPressed: () => setState(() {
                                              _showLyrics = !_showLyrics;
                                              if (_showLyrics) {
                                                _showInlineQueue = false;
                                              }
                                            }),
                                          ),
                                          if (isDownloading)
                                            Padding(
                                              padding:
                                                  const EdgeInsets.all(12),
                                              child: SizedBox(
                                                width: 22,
                                                height: 22,
                                                child:
                                                    CircularProgressIndicator(
                                                  value: progress,
                                                  strokeWidth: 2.5,
                                                  color: Colors.white,
                                                ),
                                              ),
                                            )
                                          else
                                            IconButton(
                                              tooltip: isDownloaded
                                                  ? 'Remove download'
                                                  : 'Download offline',
                                              icon: Icon(
                                                isDownloaded
                                                    ? Icons
                                                        .download_done_rounded
                                                    : Icons.download_rounded,
                                                color: isDownloaded
                                                    ? Colors.greenAccent
                                                    : Colors.white70,
                                                size: 24,
                                              ),
                                              onPressed: () async {
                                                if (isDownloaded) {
                                                  await player
                                                      .removeDownload(track);
                                                } else {
                                                  final ok = await player
                                                      .downloadTrack(track);
                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    ).showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                          ok
                                                              ? 'Saved for offline listening'
                                                              : (player
                                                                      .lastError ??
                                                                  'Download failed'),
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                }
                                              },
                                            ),
                                          IconButton(
                                            tooltip: 'Add to playlist',
                                            icon: const Icon(
                                              Icons.playlist_add_rounded,
                                              color: Colors.white70,
                                              size: 25,
                                            ),
                                            onPressed: () =>
                                                _showAddToPlaylistDialog(
                                              context,
                                              track,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: _showInlineQueue
                                                ? 'Show artwork'
                                                : 'Up next queue',
                                            icon: Icon(
                                              Icons.queue_music_rounded,
                                              color: _showInlineQueue
                                                  ? accentColor
                                                  : Colors.white70,
                                              size: 24,
                                            ),
                                            onPressed: () => setState(() {
                                              _showInlineQueue =
                                                  !_showInlineQueue;
                                              if (_showInlineQueue) {
                                                _showLyrics = false;
                                              }
                                            }),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 16),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildDesktopCinemaStage(
    BuildContext context, {
    required PlayerProvider player,
    required Track track,
    required String resolvedCover,
    required String backdropCover,
    required Color accentColor,
    required double motionSpeed,
    required double glowIntensity,
    required Duration fadeDuration,
    required bool reducedMotion,
    required bool isDownloaded,
    required bool isDownloading,
    required double? progress,
    required String rateLabel,
    required bool rateModified,
  }) {
    final screenH = MediaQuery.sizeOf(context).height;
    final availableH = screenH - 44; // outer padding
    // Exact height of title + timeline + transport + volume row below artwork.
    const double controlsH = 268.0;
    const double coverToControlsGap = 26.0;
    final double maxArtForMargins =
        (availableH - controlsH - coverToControlsGap - 104).clamp(190.0, 404.0);
    final double artSize = (screenH * 0.48).clamp(190.0, maxArtForMargins);
    final double stageH = (artSize + coverToControlsGap + controlsH)
        .clamp(420.0, availableH - 88);
    final albumText = track.album.isNotEmpty && track.album != track.title
        ? ' · ${track.album}'
        : '';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1260),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(40, 14, 36, 18),
          child: Stack(
            children: [
              // Two-Column Cinema Stage vertically bounded from Cover Top -> Volume Slider Bottom
              Center(
                child: SizedBox(
                  height: stageH,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // LEFT COLUMN: Cover pinned to top, Controls + Volume pinned to bottom
                      Expanded(
                        flex: 5,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 40),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Flexible(
                                child: Stack(
                                  alignment: Alignment.center,
                                  clipBehavior: Clip.none,
                                  children: [
                                    // Living artwork-matched backlight glow right behind the cover
                                    _ArtworkBacklightGlow(
                                      coverUrl: backdropCover,
                                      size: artSize,
                                      fallbackColor: accentColor,
                                      isPlaying: player.isPlaying,
                                      reducedMotion: reducedMotion,
                                      motionSpeed: motionSpeed,
                                      glowIntensity: glowIntensity,
                                    ),
                                  AnimatedScale(
                                    scale: reducedMotion
                                        ? 1.0
                                        : (player.isPlaying ? 1.0 : 0.93),
                                    duration: reducedMotion
                                        ? Duration.zero
                                        : const Duration(milliseconds: 380),
                                    curve: player.isPlaying
                                        ? Curves.easeOutBack
                                        : Curves.easeOutCubic,
                                    child: Container(
                                      width: artSize,
                                      height: artSize,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(24),
                                        boxShadow: [
                                          BoxShadow(
                                            color: Colors.black.withValues(
                                              alpha: player.isPlaying
                                                  ? 0.56
                                                  : 0.30,
                                            ),
                                            blurRadius:
                                                player.isPlaying ? 44 : 18,
                                            offset: Offset(
                                              0,
                                              player.isPlaying ? 24 : 10,
                                            ),
                                          ),
                                        ],
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(24),
                                        child: _DoubleTapHeartBurst(
                                          isFavorite: player.isFavorite(track),
                                          onDoubleTap: () =>
                                              player.toggleFavorite(track),
                                          child: OasisArtwork(
                                            url: resolvedCover,
                                            size: artSize,
                                            radius: 24,
                                            fallbackColor: accentColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 26),
                            // Title + Artist + Favorite
                            ConstrainedBox(
                              constraints: BoxConstraints(maxWidth: artSize + 60),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              track.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 27,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: -0.6,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            GestureDetector(
                                              onTap: () {
                                                final cb =
                                                    PlayerScreen.onSearchArtist;
                                                if (cb != null &&
                                                    track.artist
                                                        .trim()
                                                        .isNotEmpty) {
                                                  Navigator.pop(context);
                                                  cb(track.artist);
                                                }
                                              },
                                              child: MouseRegion(
                                                cursor:
                                                    SystemMouseCursors.click,
                                                child: Text(
                                                  '${track.artist}$albumText',
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    color: Colors.white70,
                                                    fontSize: 15.5,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      AnimatedFavoriteButton(
                                        isFavorite: player.isFavorite(track),
                                        onPressed: () =>
                                            player.toggleFavorite(track),
                                      ),
                                      const SizedBox(width: 2),
                                      IconButton(
                                        tooltip: 'More options',
                                        constraints: const BoxConstraints(
                                          minWidth: 36,
                                          minHeight: 36,
                                        ),
                                        padding: EdgeInsets.zero,
                                        style: IconButton.styleFrom(
                                          backgroundColor: Colors.white
                                              .withValues(alpha: 0.10),
                                        ),
                                        icon: const Icon(
                                          Icons.more_horiz_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                        onPressed: () => _showTrackOptionsSheet(
                                          context,
                                          player,
                                          track,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 18),
                                  // Timeline Scrub Bar
                                  StreamBuilder<Duration>(
                                    stream: player.positionStream,
                                    initialData: player.currentPosition,
                                    builder: (context, posSnap) {
                                      return StreamBuilder<Duration>(
                                        stream: player.durationStream,
                                        initialData: player.totalDuration,
                                        builder: (context, durSnap) {
                                          return ScrubFocusTimeline(
                                            position:
                                                posSnap.data ?? Duration.zero,
                                            duration:
                                                durSnap.data ?? Duration.zero,
                                            onSeekCommit: player.seek,
                                            onScrubbingChanged: _setScrubbing,
                                          );
                                        },
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 10),
                                  // Transport Controls
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      IconButton(
                                        tooltip: 'Shuffle',
                                        icon: Icon(
                                          Icons.shuffle_rounded,
                                          color: player.isShuffle
                                              ? accentColor
                                              : Colors.white54,
                                          size: 22,
                                        ),
                                        onPressed: player.toggleShuffle,
                                      ),
                                      IconButton(
                                        tooltip: 'Previous track',
                                        iconSize: 34,
                                        icon: const Icon(
                                          Icons.skip_previous_rounded,
                                          color: Colors.white,
                                        ),
                                        onPressed: () =>
                                            player.playPrevious(),
                                      ),
                                      IconButton(
                                        tooltip: 'Back 10s',
                                        icon: const Icon(
                                          Icons.replay_10_rounded,
                                          color: Colors.white70,
                                          size: 22,
                                        ),
                                        onPressed: () => player.skipBy(
                                          const Duration(seconds: -10),
                                        ),
                                      ),
                                      AnimatedMorphPlayPauseButton(
                                        isPlaying: player.isPlaying,
                                        isBuffering: player.isBuffering,
                                        onPressed: () => player.isPlaying
                                            ? player.pause()
                                            : player.resume(),
                                      ),
                                      IconButton(
                                        tooltip: 'Forward 10s',
                                        icon: const Icon(
                                          Icons.forward_10_rounded,
                                          color: Colors.white70,
                                          size: 22,
                                        ),
                                        onPressed: () => player.skipBy(
                                          const Duration(seconds: 10),
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Next track',
                                        iconSize: 34,
                                        icon: const Icon(
                                          Icons.skip_next_rounded,
                                          color: Colors.white,
                                        ),
                                        onPressed: () => player.playNext(),
                                      ),
                                      IconButton(
                                        tooltip:
                                            'Repeat: ${player.loopMode.name}',
                                        icon: Icon(
                                          player.loopMode == LoopMode.one
                                              ? Icons.repeat_one_rounded
                                              : Icons.repeat_rounded,
                                          color:
                                              player.loopMode == LoopMode.off
                                                  ? Colors.white54
                                                  : accentColor,
                                          size: 22,
                                        ),
                                        onPressed: player.cycleLoopMode,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  // Desktop Utility Row: Cache/Download, Speed, Inline Volume Bar
                                  Row(
                                    children: [
                                      if (isDownloading)
                                        const SizedBox(
                                          width: 20,
                                          height: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      else
                                        IconButton(
                                          tooltip: isDownloaded
                                              ? 'Remove offline copy'
                                              : 'Save offline',
                                          icon: Icon(
                                            isDownloaded
                                                ? Icons.download_done_rounded
                                                : Icons.download_rounded,
                                            color: isDownloaded
                                                ? Colors.greenAccent
                                                : Colors.white70,
                                            size: 20,
                                          ),
                                          onPressed: () async {
                                            if (isDownloaded) {
                                              await player
                                                  .removeDownload(track);
                                            } else {
                                              await player
                                                  .downloadTrack(track);
                                            }
                                          },
                                        ),
                                      const SizedBox(width: 4),
                                      InkWell(
                                        borderRadius:
                                            BorderRadius.circular(999),
                                        onTap: () => _showPlaybackSpeedSheet(
                                          context,
                                          player,
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 11,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: rateModified
                                                ? accentColor.withValues(
                                                    alpha: 0.28,
                                                  )
                                                : Colors.white.withValues(
                                                    alpha: 0.12,
                                                  ),
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            rateLabel,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 12,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const Spacer(),
                                      IconButton(
                                        tooltip: 'Mute / Unmute',
                                        icon: Icon(
                                          player.volume <= 0.01
                                              ? Icons.volume_off_rounded
                                              : (player.volume < 0.5
                                                  ? Icons.volume_down_rounded
                                                  : Icons.volume_up_rounded),
                                          color: Colors.white70,
                                          size: 20,
                                        ),
                                        onPressed: player.toggleMute,
                                      ),
                                      SizedBox(
                                        width: 116,
                                        child: SliderTheme(
                                          data: SliderTheme.of(context)
                                              .copyWith(
                                            trackHeight: 3.5,
                                            thumbShape:
                                                const RoundSliderThumbShape(
                                              enabledThumbRadius: 6,
                                            ),
                                            overlayShape:
                                                const RoundSliderOverlayShape(
                                              overlayRadius: 12,
                                            ),
                                            activeTrackColor: Colors.white,
                                            inactiveTrackColor: Colors.white24,
                                            thumbColor: Colors.white,
                                          ),
                                          child: Slider(
                                            value: player.volume.clamp(0.0, 1.0),
                                            onChanged: player.setVolume,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    // RIGHT COLUMN: Lyrics / Up Next strictly bounded to Cover Top -> Volume Bottom
                    Expanded(
                      flex: 6,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 4, 0),
                        child: AnimatedSwitcher(
                          duration: reducedMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 240),
                          child: _desktopRightTab == 0
                              ? LyricsView(
                                  key: const ValueKey('desk_lyrics'),
                                  track: track,
                                  player: player,
                                  accentColor: accentColor,
                                  showHeader: false,
                                  activeAlignment: 0.22,
                                  topPadding: 8,
                                  bottomPadding: 28,
                                  fontScaleOverride: _desktopLyricsFontScale,
                                  refreshSignal: _desktopLyricsRefreshSignal,
                                )
                              : _InlineQueuePanel(
                                  key: const ValueKey('desk_queue'),
                                  player: player,
                                  track: track,
                                  resolvedCover: resolvedCover,
                                  accentColor: accentColor,
                                  compactDesktop: true,
                                  onCollapse: () => setState(
                                    () => _desktopRightTab = 0,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    ],
                  ),
                ),
              ),
              // Minimal Top-Left Close + Quality Pill (Top-right completely uncluttered!)
              Positioned(
                top: 4,
                left: 0,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Close player (Esc)',
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                      ),
                      icon: const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                      onPressed: () => Navigator.pop(context),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(OasisRadii.pill),
                      ),
                      child: Text(
                        _audioQualityLabel(track),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ),
                    if (player.isSleepTimerActive) ...[
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(OasisRadii.pill),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(OasisRadii.pill),
                          onTap: () => _showSleepTimerSheet(context, player),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.bedtime_rounded,
                                  color: Colors.white,
                                  size: 13,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  player.sleepAtTrackEnd
                                      ? 'END'
                                      : _formatSleepRemaining(
                                          player.sleepRemaining!,
                                        ),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              // Single Discreet Bottom-Right Floating Pill (Apple Music style)
              Positioned(
                right: 4,
                bottom: 4,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(OasisRadii.pill),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(OasisRadii.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_desktopRightTab == 0) ...[
                            IconButton(
                              tooltip: 'Text size',
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.text_fields_rounded,
                                color: Colors.white70,
                                size: 17,
                              ),
                              onPressed: _cycleDesktopLyricsFontScale,
                            ),
                            IconButton(
                              tooltip: 'Refresh lyrics',
                              constraints: const BoxConstraints(
                                minWidth: 34,
                                minHeight: 34,
                              ),
                              padding: EdgeInsets.zero,
                              icon: const Icon(
                                Icons.refresh_rounded,
                                color: Colors.white70,
                                size: 18,
                              ),
                              onPressed: () => setState(
                                () => _desktopLyricsRefreshSignal++,
                              ),
                            ),
                            Container(
                              width: 1,
                              height: 18,
                              margin: const EdgeInsets.symmetric(horizontal: 4),
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ],
                          _DesktopStageTab(
                            label: 'Lyrics',
                            icon: Icons.lyrics_rounded,
                            selected: _desktopRightTab == 0,
                            accent: accentColor,
                            compact: true,
                            onTap: () => setState(() => _desktopRightTab = 0),
                          ),
                          const SizedBox(width: 2),
                          _DesktopStageTab(
                            label: '${player.currentQueue.length}',
                            icon: Icons.queue_music_rounded,
                            selected: _desktopRightTab == 1,
                            accent: accentColor,
                            compact: true,
                            onTap: () => setState(() => _desktopRightTab = 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAtmosphereSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer<ThemeProvider>(
        builder: (_, tp, __) {
          final p = ctx.oasis;
          final speed = tp.playerMotionSpeed;
          final glow = tp.playerGlowIntensity;
          final speedLabel = speed <= 0.01
              ? 'Static'
              : (speed < 0.42
                  ? 'Calm · ${(speed * 100).round()}%'
                  : (speed < 0.72
                      ? 'Balanced · ${(speed * 100).round()}%'
                      : 'Lively · ${(speed * 100).round()}%'));
          return AppleGlassSheet(
            tintColor: p.accent,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Player atmosphere',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 16),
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
                      speedLabel,
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: speed,
                  activeColor: p.accent,
                  inactiveColor: p.border,
                  onChanged: tp.setPlayerMotionSpeed,
                ),
                const SizedBox(height: 6),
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
                      '${(glow * 100).round()}%',
                      style: TextStyle(
                        color: p.textSecondary,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                Slider(
                  value: glow,
                  activeColor: p.accent,
                  inactiveColor: p.border,
                  onChanged: tp.setPlayerGlowIntensity,
                ),
                const SizedBox(height: 8),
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
                        selected: (speed - preset.$2).abs() < 0.06 &&
                            (glow - preset.$3).abs() < 0.08,
                        onSelected: (_) {
                          tp.setPlayerMotionSpeed(preset.$2);
                          tp.setPlayerGlowIntensity(preset.$3);
                        },
                      ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  void _showTrackOptionsSheet(
    BuildContext context,
    PlayerProvider player,
    Track track,
  ) {
    final p = context.oasis;
    final albumTitle = track.album.isNotEmpty ? track.album : track.title;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Consumer<PlayerProvider>(
        builder: (_, pp, __) {
          final artistSaved = pp.isArtistSaved(track.artist);
          final albumSaved = pp.isAlbumSaved(
            identifier: track.identifier,
            title: albumTitle,
            artist: track.artist,
          );
          final rateLabel =
              '${pp.playbackRate.toStringAsFixed(pp.playbackRate == pp.playbackRate.roundToDouble() ? 1 : 2)}x';
          final sleepLabel = !pp.isSleepTimerActive
              ? 'Off'
              : (pp.sleepAtTrackEnd
                  ? 'End of track'
                  : _formatSleepRemaining(pp.sleepRemaining!));
          return AppleGlassSheet(
            tintColor: p.accent,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(height: 12),
                  // Inline volume control moved into options menu on mobile
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Row(
                      children: [
                        Icon(
                          pp.volume <= 0.01
                              ? Icons.volume_off_rounded
                              : (pp.volume < 0.5
                                  ? Icons.volume_down_rounded
                                  : Icons.volume_up_rounded),
                          color: p.textSecondary,
                          size: 20,
                        ),
                        Expanded(
                          child: SliderTheme(
                            data: SliderTheme.of(ctx).copyWith(
                              activeTrackColor: p.accent,
                              inactiveTrackColor: p.border,
                              thumbColor: p.accent,
                              trackHeight: 3,
                              thumbShape: const RoundSliderThumbShape(
                                enabledThumbRadius: 7,
                              ),
                              overlayShape: const RoundSliderOverlayShape(
                                overlayRadius: 16,
                              ),
                            ),
                            child: Slider(
                              value: pp.volume.clamp(0.0, 1.0),
                              onChanged: pp.setVolume,
                            ),
                          ),
                        ),
                        SizedBox(
                          width: 36,
                          child: Text(
                            '${(pp.volume * 100).round()}%',
                            textAlign: TextAlign.end,
                            style: OasisText.caption.copyWith(
                              color: p.textSecondary,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Divider(color: p.border, height: 14),
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.radar_rounded, color: p.accent),
                    title: Text(
                      'Similar tracks',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    subtitle: Text(
                      'Discover songs like "${track.title}"',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      SimilarTracksSheet.show(context, track);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.auto_awesome_rounded, color: p.accent),
                    title: Text(
                      'Player atmosphere',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    subtitle: Text(
                      'Adjust backdrop motion & glow',
                      style: TextStyle(color: p.textSecondary),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showAtmosphereSheet(context);
                    },
                  ),
                  SwitchListTile(
                    dense: true,
                    secondary: Icon(
                      Icons.all_inclusive_rounded,
                      color: pp.autoplayEnabled ? p.accent : p.textSecondary,
                    ),
                    title: Text(
                      'Autoplay (same artist)',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    subtitle: Text(
                      'Keep playing tracks by the same artist',
                      style: TextStyle(color: p.textSecondary),
                    ),
                    value: pp.autoplayEnabled,
                    onChanged: pp.setAutoplayEnabled,
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.tune_rounded, color: p.textSecondary),
                    title: Text(
                      'Equalizer',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      EqualizerSheet.show(context);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.speed_rounded, color: p.textSecondary),
                    title: Text(
                      'Playback speed',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    trailing: Text(
                      rateLabel,
                      style: TextStyle(
                        color: (pp.playbackRate - 1.0).abs() > 0.01
                            ? p.accent
                            : p.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showPlaybackSpeedSheet(context, pp);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(
                      pp.isSleepTimerActive
                          ? Icons.bedtime_rounded
                          : Icons.bedtime_outlined,
                      color: pp.isSleepTimerActive ? p.accent : p.textSecondary,
                    ),
                    title: Text(
                      'Sleep timer',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    trailing: Text(
                      sleepLabel,
                      style: TextStyle(
                        color: pp.isSleepTimerActive
                            ? p.accent
                            : p.textSecondary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showSleepTimerSheet(context, pp);
                    },
                  ),
                  Divider(color: p.border, height: 12),
                  ListTile(
                    dense: true,
                    leading: Icon(
                      artistSaved
                          ? Icons.person_rounded
                          : Icons.person_add_alt_rounded,
                      color: artistSaved ? p.accent : p.textSecondary,
                    ),
                    title: Text(
                      artistSaved ? 'Remove saved artist' : 'Save artist',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    subtitle: Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary),
                    ),
                    onTap: () {
                      pp.toggleSaveArtist(
                        name: track.artist,
                        coverUrl: track.albumCover,
                        tracks: [track],
                      );
                      Navigator.pop(ctx);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(
                      albumSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      color: albumSaved ? p.accent : p.textSecondary,
                    ),
                    title: Text(
                      albumSaved ? 'Remove saved album' : 'Save album',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    subtitle: Text(
                      albumTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.textSecondary),
                    ),
                    onTap: () {
                      pp.toggleSaveAlbum(
                        title: albumTitle,
                        artist: track.artist,
                        coverUrl: track.albumCover,
                        identifier: track.identifier,
                        tracks: [track],
                      );
                      Navigator.pop(ctx);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.playlist_add_rounded,
                      color: p.textSecondary,
                    ),
                    title: Text(
                      'Add to playlist',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    onTap: () {
                      Navigator.pop(ctx);
                      _showAddToPlaylistDialog(context, track);
                    },
                  ),
                  ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.copy_rounded,
                      color: p.textSecondary,
                    ),
                    title: Text(
                      'Copy track info',
                      style: TextStyle(color: p.textPrimary),
                    ),
                    onTap: () {
                      Clipboard.setData(
                        ClipboardData(text: '${track.title} – ${track.artist}'),
                      );
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied track info')),
                      );
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showAddToPlaylistDialog(BuildContext context, Track track) {
    final playerProvider = context.read<PlayerProvider>();
    final availablePlaylists =
        playerProvider.playlists.where((p) => p.name != 'Favorites').toList();

    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Add to Playlist'),
        content: SizedBox(
          width: double.maxFinite,
          child: availablePlaylists.isEmpty
              ? const Text('No playlists created yet')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: availablePlaylists.length,
                  itemBuilder: (_, index) {
                    final playlist = availablePlaylists[index];
                    return ListTile(
                      title: Text(playlist.name),
                      leading: const Icon(Icons.queue_music),
                      onTap: () {
                        playerProvider.addTrackToPlaylist(track, playlist);
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Added to ${playlist.name}')),
                        );
                      },
                    );
                  },
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

/// Interactive focus-mode seek timeline inspired by Open UI SoundCloud 1365151233.
/// - Anchors the timeline track horizontally while elevating attention during drag.
/// - Separates preview scrub position from committed playback position.
/// - Restores the starting position on gesture cancel or Escape key.
/// - Provides full keyboard navigation (ArrowLeft/Right ±5s, Shift ±15s, Home/End).
/// - Respects reduced motion by removing scale/translation animations.
class ScrubFocusTimeline extends StatefulWidget {
  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeekCommit;
  final ValueChanged<bool>? onScrubbingChanged;

  const ScrubFocusTimeline({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeekCommit,
    this.onScrubbingChanged,
  });

  @override
  State<ScrubFocusTimeline> createState() => _ScrubFocusTimelineState();
}

class _ScrubFocusTimelineState extends State<ScrubFocusTimeline> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'scrub_timeline');
  bool _isScrubbing = false;
  bool _isFocused = false;
  bool _keyboardFocus = false;
  bool _showRemaining = false;
  double? _previewFraction;
  Duration? _startPosition;

  double get _maxMs =>
      widget.duration.inMilliseconds > 0
          ? widget.duration.inMilliseconds.toDouble()
          : 1.0;

  double get _restingFraction => widget.duration.inMilliseconds > 0
      ? (widget.position.inMilliseconds / _maxMs).clamp(0.0, 1.0)
      : 0.0;

  double get _activeFraction => _previewFraction ?? _restingFraction;

  Duration get _displayPosition {
    if (_isScrubbing && _previewFraction != null) {
      return Duration(milliseconds: (_previewFraction! * _maxMs).round());
    }
    return widget.position;
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  void _beginScrub(double fraction) {
    if (widget.duration.inMilliseconds <= 0) return;
    setState(() {
      _isScrubbing = true;
      _startPosition = widget.position;
      _previewFraction = fraction.clamp(0.0, 1.0);
    });
    widget.onScrubbingChanged?.call(true);
  }

  void _updateScrub(double fraction) {
    if (!_isScrubbing) return;
    setState(() {
      _previewFraction = fraction.clamp(0.0, 1.0);
    });
  }

  void _commitScrub() {
    if (!_isScrubbing) return;
    final target = Duration(
      milliseconds: ((_previewFraction ?? _restingFraction) * _maxMs).round(),
    );
    setState(() {
      _isScrubbing = false;
      _previewFraction = null;
      _startPosition = null;
    });
    widget.onScrubbingChanged?.call(false);
    widget.onSeekCommit(target);
  }

  void _cancelScrub() {
    if (!_isScrubbing) return;
    final restored = _startPosition;
    setState(() {
      _isScrubbing = false;
      _previewFraction = null;
      _startPosition = null;
    });
    widget.onScrubbingChanged?.call(false);
    if (restored != null) {
      // Do not commit the preview position; keep playback anchored at start.
      debugPrint('Scrub cancelled; keeping ${_formatTrackDuration(restored)}');
    }
  }

  void _stepBy(Duration delta) {
    if (widget.duration.inMilliseconds <= 0) return;
    final nextMs = (widget.position.inMilliseconds + delta.inMilliseconds)
        .clamp(0, widget.duration.inMilliseconds);
    widget.onSeekCommit(Duration(milliseconds: nextMs));
  }

  double _fractionFromLocalDx(double dx, double width) {
    if (width <= 0) return 0.0;
    return (dx / width).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final animDuration =
        reducedMotion ? Duration.zero : const Duration(milliseconds: 220);
    final canSeek = widget.duration.inMilliseconds > 0;
    final displayPos = _displayPosition;
    final fraction = _activeFraction;

    return Semantics(
      label: 'Playback progress',
      value:
          '${_formatTrackDuration(displayPos)} of ${_formatTrackDuration(widget.duration)}',
      increasedValue: _formatTrackDuration(
        Duration(
          milliseconds: (displayPos.inMilliseconds + 5000)
              .clamp(0, widget.duration.inMilliseconds),
        ),
      ),
      decreasedValue: _formatTrackDuration(
        Duration(
          milliseconds: (displayPos.inMilliseconds - 5000)
              .clamp(0, widget.duration.inMilliseconds),
        ),
      ),
      onIncrease: canSeek ? () => _stepBy(const Duration(seconds: 5)) : null,
      onDecrease: canSeek ? () => _stepBy(const Duration(seconds: -5)) : null,
      child: Focus(
        focusNode: _focusNode,
        onFocusChange: (focused) => setState(() {
          _isFocused = focused;
          if (!focused) _keyboardFocus = false;
        }),
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          if (!_keyboardFocus) setState(() => _keyboardFocus = true);
          final key = event.logicalKey;
          final shift = HardwareKeyboard.instance.isShiftPressed;
          final step = Duration(seconds: shift ? 15 : 5);

          if (key == LogicalKeyboardKey.escape && _isScrubbing) {
            _cancelScrub();
            return KeyEventResult.handled;
          }
          if (!canSeek) return KeyEventResult.ignored;
          if (key == LogicalKeyboardKey.arrowRight) {
            _stepBy(step);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.arrowLeft) {
            _stepBy(-step);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.home) {
            widget.onSeekCommit(Duration.zero);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.end) {
            widget.onSeekCommit(widget.duration);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final thumbX = (fraction * width).clamp(0.0, width);
            const pillWidth = 104.0;
            final pillLeft =
                (thumbX - pillWidth / 2).clamp(0.0, (width - pillWidth).clamp(0.0, width));

            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Floating enlarged timestamp pill during active scrub
                SizedBox(
                  height: 36,
                  width: width,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      if (_isScrubbing)
                        Positioned(
                          left: pillLeft,
                          bottom: 2,
                          width: pillWidth,
                          child: AnimatedScale(
                            duration: animDuration,
                            curve: Curves.easeOutCubic,
                            scale: reducedMotion ? 1.0 : 1.06,
                            child: Container(
                              key: const Key('scrub_floating_timestamp'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Text(
                                '${_formatTrackDuration(displayPos)} / ${_formatTrackDuration(widget.duration)}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                // Anchored scrub bar with direct horizontal pointer tracking
                GestureDetector(
                  key: const Key('scrub_timeline_track'),
                  behavior: HitTestBehavior.opaque,
                  onTapDown: canSeek
                      ? (d) {
                          _keyboardFocus = false;
                          _beginScrub(
                            _fractionFromLocalDx(d.localPosition.dx, width),
                          );
                        }
                      : null,
                  onTapUp: canSeek ? (_) => _commitScrub() : null,
                  onTapCancel: canSeek ? _cancelScrub : null,
                  onHorizontalDragStart: canSeek
                      ? (d) {
                          _keyboardFocus = false;
                          _focusNode.requestFocus();
                          _beginScrub(
                            _fractionFromLocalDx(d.localPosition.dx, width),
                          );
                        }
                      : null,
                  onHorizontalDragUpdate: canSeek
                      ? (d) => _updateScrub(
                            _fractionFromLocalDx(d.localPosition.dx, width),
                          )
                      : null,
                  onHorizontalDragEnd: canSeek ? (_) => _commitScrub() : null,
                  onHorizontalDragCancel: canSeek ? _cancelScrub : null,
                  child: AnimatedContainer(
                    duration: animDuration,
                    curve: Curves.easeOutCubic,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: (_isFocused && _keyboardFocus)
                        ? BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.24),
                              width: 1.2,
                            ),
                          )
                        : null,
                    padding: EdgeInsets.symmetric(
                      horizontal: (_isFocused && _keyboardFocus) ? 6 : 0,
                    ),
                    child: LayoutBuilder(
                      builder: (context, inner) {
                        final barWidth = inner.maxWidth;
                        final activeWidth =
                            (fraction * barWidth).clamp(0.0, barWidth);
                        final trackHeight = _isScrubbing ? 10.0 : 4.5;
                        final thumbSize = _isScrubbing ? 18.0 : 12.0;

                        return Stack(
                          alignment: Alignment.centerLeft,
                          clipBehavior: Clip.none,
                          children: [
                            // Inactive track
                            AnimatedContainer(
                              duration: animDuration,
                              curve: Curves.easeOutCubic,
                              width: barWidth,
                              height: trackHeight,
                              decoration: BoxDecoration(
                                color: Colors.white24,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            // Active progress fill
                            AnimatedContainer(
                              duration: animDuration,
                              curve: Curves.easeOutCubic,
                              width: activeWidth,
                              height: trackHeight,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(999),
                              ),
                            ),
                            // Thumb anchored directly on the scrub head
                            Positioned(
                              left: (activeWidth - thumbSize / 2)
                                  .clamp(0.0, (barWidth - thumbSize).clamp(0.0, barWidth)),
                              child: AnimatedContainer(
                                duration: animDuration,
                                curve: Curves.easeOutCubic,
                                width: thumbSize,
                                height: thumbSize,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  shape: BoxShape.circle,
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(
                                        alpha: _isScrubbing ? 0.45 : 0.25,
                                      ),
                                      blurRadius: _isScrubbing ? 10 : 4,
                                      offset: const Offset(0, 2),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                AnimatedOpacity(
                  duration: animDuration,
                  opacity: _isScrubbing ? 0.45 : 1.0,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _formatTrackDuration(displayPos),
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        GestureDetector(
                          onTap: () =>
                              setState(() => _showRemaining = !_showRemaining),
                          child: MouseRegion(
                            cursor: SystemMouseCursors.click,
                            child: Text(
                              _showRemaining && widget.duration > displayPos
                                  ? '-${_formatTrackDuration(widget.duration - displayPos)}'
                                  : _formatTrackDuration(widget.duration),
                              style: const TextStyle(
                                color: Colors.white54,
                                fontSize: 12,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Morphing volume pill anchored strictly at the bottom-right button position.
/// Inspired by Open UI Apple Music Sing 1087415773:
/// - Expands vertically upward from the same circular anchor (no detached overlay).
/// - Icon stays anchored at the bottom while the frosted fill level tracks volume.
/// - Supports direct vertical drag, auto-collapse after inactivity, and mid-flight reversal.
/// - Keyboard: Enter/Space toggle, ArrowUp/ArrowDown ±5%, M mute, Escape cancel & restore.
/// - Reduced motion removes overshoot and stretch scaling.
class MorphVolumeControl extends StatefulWidget {
  final double volume;
  final ValueChanged<double> onVolumeChanged;
  final bool expanded;
  final ValueChanged<bool> onExpandedChanged;
  final FocusNode? anchorFocusNode;
  final Duration autoCollapseDelay;
  final bool onDarkSurface;

  const MorphVolumeControl({
    super.key,
    required this.volume,
    required this.onVolumeChanged,
    required this.expanded,
    required this.onExpandedChanged,
    this.anchorFocusNode,
    this.autoCollapseDelay = const Duration(milliseconds: 2800),
    this.onDarkSurface = true,
  });

  @override
  State<MorphVolumeControl> createState() => _MorphVolumeControlState();
}

class _MorphVolumeControlState extends State<MorphVolumeControl>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final FocusNode _internalFocus;
  Timer? _collapseTimer;
  double? _openVolume;
  double _lastNonZeroVolume = 0.8;
  bool _isDragging = false;
  bool _isFocused = false;

  static const double _collapsedSize = 44.0;
  static const double _expandedWidth = 50.0;
  static const double _expandedHeight = 172.0;

  FocusNode get _focusNode => widget.anchorFocusNode ?? _internalFocus;

  @override
  void initState() {
    super.initState();
    _internalFocus = FocusNode(debugLabel: 'morph_volume');
    if (widget.volume > 0) _lastNonZeroVolume = widget.volume;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: widget.expanded ? 1.0 : 0.0,
    );
    if (widget.expanded) _scheduleAutoCollapse();
  }

  @override
  void didUpdateWidget(covariant MorphVolumeControl oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.volume > 0) _lastNonZeroVolume = widget.volume;

    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (oldWidget.expanded != widget.expanded) {
      if (widget.expanded) {
        _openVolume = widget.volume;
        if (reducedMotion) {
          _controller.value = 1.0;
        } else {
          _controller.duration = const Duration(milliseconds: 280);
          _controller.forward();
        }
        _scheduleAutoCollapse();
      } else {
        _collapseTimer?.cancel();
        if (reducedMotion) {
          _controller.value = 0.0;
        } else {
          _controller.duration = const Duration(milliseconds: 200);
          _controller.reverse();
        }
      }
    }
  }

  @override
  void dispose() {
    _collapseTimer?.cancel();
    _controller.dispose();
    _internalFocus.dispose();
    super.dispose();
  }

  void _scheduleAutoCollapse() {
    _collapseTimer?.cancel();
    if (!widget.expanded || _isDragging) return;
    _collapseTimer = Timer(widget.autoCollapseDelay, () {
      if (mounted && widget.expanded && !_isDragging) {
        widget.onExpandedChanged(false);
      }
    });
  }

  void _toggleExpanded() {
    widget.onExpandedChanged(!widget.expanded);
  }

  void _cancelAndRestore() {
    final prev = _openVolume;
    _collapseTimer?.cancel();
    widget.onExpandedChanged(false);
    if (prev != null && _isDragging) {
      widget.onVolumeChanged(prev);
    }
    _isDragging = false;
    _focusNode.requestFocus();
  }

  void _updateVolumeFromLocalDy(double dy, double height) {
    // Bottom = 0.0, Top = 1.0
    final value = (1.0 - (dy / height)).clamp(0.0, 1.0);
    widget.onVolumeChanged(value);
  }

  void _stepVolume(double delta) {
    final next = (widget.volume + delta).clamp(0.0, 1.0);
    widget.onVolumeChanged(next);
    if (!widget.expanded) {
      widget.onExpandedChanged(true);
    } else {
      _scheduleAutoCollapse();
    }
  }

  void _toggleMute() {
    if (widget.volume > 0) {
      _lastNonZeroVolume = widget.volume;
      widget.onVolumeChanged(0.0);
    } else {
      widget.onVolumeChanged(_lastNonZeroVolume);
    }
    if (widget.expanded) _scheduleAutoCollapse();
  }

  IconData _volumeIcon(double v) {
    if (v <= 0.001) return Icons.volume_off_rounded;
    if (v < 0.5) return Icons.volume_down_rounded;
    return Icons.volume_up_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final percent = (widget.volume * 100).round();
    final p = context.oasis;
    final useDark = widget.onDarkSurface;
    final shellColor = useDark ? Colors.white : p.surface;
    final shellAlphaExpanded = useDark ? 0.16 : 0.96;
    final borderBaseColor = useDark ? Colors.white : p.textPrimary;
    final borderAlphaExpanded = useDark ? 0.25 : 0.16;
    final focusBorderColor = useDark ? Colors.white : p.accent;
    final fillColor = useDark ? Colors.white.withValues(alpha: 0.85) : p.accent;
    final labelOnEmpty = useDark ? Colors.white : p.textPrimary;
    final labelOnFill = useDark ? Colors.black87 : p.onAccent;
    final iconOnEmpty = useDark ? Colors.white70 : p.textSecondary;
    final iconOnFill = useDark ? Colors.black87 : p.onAccent;

    return Semantics(
      label: 'Volume',
      value: '$percent%',
      increasedValue: '${((widget.volume + 0.05).clamp(0.0, 1.0) * 100).round()}%',
      decreasedValue: '${((widget.volume - 0.05).clamp(0.0, 1.0) * 100).round()}%',
      onIncrease: () => _stepVolume(0.05),
      onDecrease: () => _stepVolume(-0.05),
      child: Focus(
        focusNode: _focusNode,
        onFocusChange: (f) => setState(() => _isFocused = f),
        onKeyEvent: (node, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final key = event.logicalKey;

          if (key == LogicalKeyboardKey.enter ||
              key == LogicalKeyboardKey.space) {
            _toggleExpanded();
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.arrowUp) {
            _stepVolume(0.05);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.arrowDown) {
            _stepVolume(-0.05);
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.keyM) {
            _toggleMute();
            return KeyEventResult.handled;
          }
          if (key == LogicalKeyboardKey.escape && widget.expanded) {
            _cancelAndRestore();
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final rawT = _controller.value;
            final t = reducedMotion
                ? rawT
                : Curves.easeOutBack.transform(rawT).clamp(0.0, 1.08);
            final clampedT = rawT.clamp(0.0, 1.0);

            final width = lerpDouble(_collapsedSize, _expandedWidth, t)!
                .clamp(_collapsedSize, _expandedWidth + 4);
            final height = lerpDouble(_collapsedSize, _expandedHeight, t)!
                .clamp(_collapsedSize, _expandedHeight + 10);
            final fillHeight = (height * widget.volume).clamp(0.0, height);
            final stretchScale =
                (!reducedMotion && _isDragging) ? 1.03 : 1.0;

            return Align(
              alignment: Alignment.bottomCenter,
              child: AnimatedScale(
                duration: reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 140),
                scale: stretchScale,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(width / 2),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: lerpDouble(0, 16, clampedT)!,
                      sigmaY: lerpDouble(0, 16, clampedT)!,
                    ),
                    child: GestureDetector(
                      key: const Key('morph_volume_surface'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _toggleExpanded,
                      onVerticalDragStart: widget.expanded
                          ? (d) {
                              setState(() {
                                _isDragging = true;
                                _openVolume = widget.volume;
                              });
                              _collapseTimer?.cancel();
                              _updateVolumeFromLocalDy(
                                d.localPosition.dy,
                                height,
                              );
                            }
                          : null,
                      onVerticalDragUpdate: widget.expanded
                          ? (d) => _updateVolumeFromLocalDy(
                                d.localPosition.dy,
                                height,
                              )
                          : null,
                      onVerticalDragEnd: widget.expanded
                          ? (_) {
                              setState(() => _isDragging = false);
                              _scheduleAutoCollapse();
                            }
                          : null,
                      onVerticalDragCancel: widget.expanded
                          ? _cancelAndRestore
                          : null,
                      child: Container(
                        width: width,
                        height: height,
                        decoration: BoxDecoration(
                          color: shellColor.withValues(
                            alpha: lerpDouble(0.0, shellAlphaExpanded, clampedT)!,
                          ),
                          borderRadius: BorderRadius.circular(width / 2),
                          border: Border.all(
                            color: (_isFocused &&
                                    FocusManager.instance.highlightMode ==
                                        FocusHighlightMode.traditional)
                                ? focusBorderColor
                                : borderBaseColor.withValues(
                                    alpha: lerpDouble(0.0, borderAlphaExpanded, clampedT)!,
                                  ),
                            width: (_isFocused &&
                                    FocusManager.instance.highlightMode ==
                                        FocusHighlightMode.traditional)
                                ? 1.8
                                : 1.0,
                          ),
                          boxShadow: !useDark && clampedT > 0.08
                              ? [
                                  BoxShadow(
                                    color: p.shadow.withValues(
                                      alpha: p.shadow.a * clampedT * 1.4,
                                    ),
                                    blurRadius: 16 * clampedT,
                                    offset: const Offset(0, 6),
                                  ),
                                ]
                              : null,
                        ),
                        child: Stack(
                          alignment: Alignment.bottomCenter,
                          children: [
                            // Rising pill fill level (only visible when expanded)
                            if (clampedT > 0.02)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                height: fillHeight,
                                child: Opacity(
                                  opacity: clampedT,
                                  child: Container(
                                    color: fillColor,
                                  ),
                                ),
                              ),
                            // Percent readout near the top when expanded
                            if (clampedT > 0.55)
                              Positioned(
                                top: 12,
                                left: 0,
                                right: 0,
                                child: Opacity(
                                  opacity: ((clampedT - 0.55) / 0.45)
                                      .clamp(0.0, 1.0),
                                  child: Text(
                                    '$percent',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: widget.volume > 0.82
                                          ? labelOnFill
                                          : labelOnEmpty,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            // Speaker icon remains permanently anchored at bottom
                            SizedBox(
                              width: _collapsedSize,
                              height: _collapsedSize,
                              child: Icon(
                                _volumeIcon(widget.volume),
                                color: (clampedT > 0.4 && widget.volume > 0.16)
                                    ? iconOnFill
                                    : iconOnEmpty,
                                size: 22,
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
          },
        ),
      ),
    );
  }
}

class _DynamicBackground extends StatefulWidget {
  final String imageUrl;
  final Color fallbackColor;
  final bool isPlaying;
  final bool reducedMotion;
  final double motionSpeed;
  final double glowIntensity;

  const _DynamicBackground({
    required this.imageUrl,
    required this.fallbackColor,
    this.isPlaying = true,
    this.reducedMotion = false,
    this.motionSpeed = 0.32,
    this.glowIntensity = 0.70,
  });

  @override
  State<_DynamicBackground> createState() => _DynamicBackgroundState();
}

class _DynamicBackgroundState extends State<_DynamicBackground>
    with TickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _phase = ValueNotifier<double>(0.0);
  Duration _lastElapsed = Duration.zero;
  late final AnimationController _paletteAnim;
  late List<Color> _fromColors;
  late List<Color> _toColors;

  double _cycleSecondsForSpeed(double speed) {
    final s = speed.clamp(0.05, 1.0);
    // Maps 0.05 -> 42s (ultra calm), 0.32 -> ~29s, 0.5 -> ~21s, 1.0 -> 8s.
    return (42.0 - (s * 34.0)).clamp(8.0, 42.0);
  }

  @override
  void initState() {
    super.initState();
    final seed = widget.imageUrl.isNotEmpty
        ? _deriveFallbackPalette(const Color(0xFF1F2026))
        : _deriveFallbackPalette(widget.fallbackColor);
    _fromColors = seed;
    _toColors = seed;
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
      _lastElapsed = elapsed;
      if (dt <= 0 || dt > 0.25) return;
      final dur = _cycleSecondsForSpeed(widget.motionSpeed);
      _phase.value = (_phase.value + dt / dur) % 1.0;
    });
    _paletteAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
      value: 1.0,
    );
    _syncMotion();
    _updatePalette();
  }

  @override
  void didUpdateWidget(covariant _DynamicBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.reducedMotion != widget.reducedMotion ||
        (oldWidget.motionSpeed <= 0.01) != (widget.motionSpeed <= 0.01)) {
      _syncMotion();
    }
    if (oldWidget.imageUrl != widget.imageUrl) {
      _updatePalette();
    } else if (oldWidget.fallbackColor != widget.fallbackColor &&
        widget.imageUrl.isEmpty) {
      _setPalette(_deriveFallbackPalette(widget.fallbackColor));
    }
  }

  void _syncMotion() {
    final shouldRun = !widget.reducedMotion &&
        widget.isPlaying &&
        widget.motionSpeed > 0.01;
    if (!shouldRun) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _phase.dispose();
    _paletteAnim.dispose();
    super.dispose();
  }

  /// Prevents darkened yellows (e.g. Trench black+yellow) from turning muddy olive-green
  /// by gently warming their hue toward golden-amber as lightness decreases.
  double _warmDarkYellowHue(double hue, double lightness) {
    if (hue >= 42 && hue <= 76 && lightness < 0.44) {
      final t = ((0.44 - lightness) / 0.30).clamp(0.0, 1.0);
      return (hue - 14.0 * t + 360.0) % 360.0;
    }
    return hue;
  }

  /// Creates an authentic depth shade from a real cover color without inventing
  /// unrelated hues (e.g. keeping yellow covers yellow/amber/bronze, never green).
  Color _harmonizeAnalogous(
    Color anchor, {
    required double hueShiftDeg,
    required double lightness,
    double satScale = 0.96,
  }) {
    final a = HSLColor.fromColor(anchor);
    final sat = a.saturation < 0.10
        ? a.saturation
        : (a.saturation * satScale).clamp(0.24, 0.92);
    final rawHue = (a.hue + hueShiftDeg + 360.0) % 360.0;
    final hue = _warmDarkYellowHue(rawHue, lightness);
    return a
        .withHue(hue)
        .withSaturation(sat)
        .withLightness(lightness.clamp(0.08, 0.56))
        .toColor();
  }

  /// Ensures extracted cover colors feel lush and luminous like Apple Music
  /// while staying strictly faithful to the album art's actual palette.
  Color _liftGlowColor(Color raw, {double minL = 0.26, double maxL = 0.50}) {
    final hsl = HSLColor.fromColor(raw);
    final sat = hsl.saturation < 0.08
        ? hsl.saturation
        : (hsl.saturation * 1.15).clamp(0.26, 0.92);
    final light = hsl.lightness.clamp(minL, maxL);
    final hue = _warmDarkYellowHue(hsl.hue, light);
    return hsl.withHue(hue).withSaturation(sat).withLightness(light).toColor();
  }

  List<Color> _deriveFallbackPalette(Color base) {
    final c0 = _liftGlowColor(base, minL: 0.24, maxL: 0.44);
    final isNeutral = HSLColor.fromColor(base).saturation < 0.12;
    if (isNeutral) {
      return const [
        Color(0xFF282932),
        Color(0xFF1F2028),
        Color(0xFF181920),
        Color(0xFF101116),
      ];
    }
    return [
      c0,
      _harmonizeAnalogous(c0, hueShiftDeg: -12, lightness: 0.32, satScale: 0.92),
      _harmonizeAnalogous(c0, hueShiftDeg: 14, lightness: 0.22, satScale: 0.82),
      _harmonizeAnalogous(c0, hueShiftDeg: -8, lightness: 0.13, satScale: 0.65),
    ];
  }

  void _setPalette(List<Color> next) {
    if (!mounted) return;
    _fromColors = _currentBlendedColors();
    _toColors = next;
    if (widget.reducedMotion) {
      _paletteAnim.value = 1.0;
    } else {
      _paletteAnim.forward(from: 0.0);
    }
  }

  List<Color> _currentBlendedColors() {
    final curved = Curves.easeOutCubic.transform(_paletteAnim.value);
    return List<Color>.generate(
      4,
      (i) => Color.lerp(_fromColors[i], _toColors[i], curved) ?? _toColors[i],
    );
  }

  Future<void> _updatePalette() async {
    if (widget.imageUrl.isEmpty) {
      _setPalette(_deriveFallbackPalette(widget.fallbackColor));
      return;
    }
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        NetworkImage(widget.imageUrl),
        maximumColorCount: 24,
      );
      if (!mounted) return;

      // Prefer actual dominant palette swatches ranked by pixel population so
      // compression artifacts never hijack the background color.
      final ranked = palette.paletteColors.toList()
        ..sort((a, b) => b.population.compareTo(a.population));
      final rich = ranked
          .map((s) => s.color)
          .where((c) {
            final hsl = HSLColor.fromColor(c);
            return hsl.saturation >= 0.24 &&
                hsl.lightness >= 0.14 &&
                hsl.lightness <= 0.86;
          })
          .toList();

      final fallbackSwatches = <Color>[
        if (palette.vibrantColor != null) palette.vibrantColor!.color,
        if (palette.lightVibrantColor != null)
          palette.lightVibrantColor!.color,
        if (palette.darkVibrantColor != null) palette.darkVibrantColor!.color,
        if (palette.mutedColor != null) palette.mutedColor!.color,
        if (palette.dominantColor != null) palette.dominantColor!.color,
      ];
      final source = rich.isNotEmpty ? rich : fallbackSwatches;

      if (source.isEmpty) {
        _setPalette(_deriveFallbackPalette(widget.fallbackColor));
        return;
      }

      double hueDiff(Color a, Color b) {
        final ha = HSLColor.fromColor(a).hue;
        final hb = HSLColor.fromColor(b).hue;
        final d = (ha - hb).abs() % 360.0;
        return d > 180.0 ? 360.0 - d : d;
      }

      final c0 = _liftGlowColor(source[0], minL: 0.34, maxL: 0.50);

      // Pick genuine distinct hues from the cover only when they truly exist.
      Color? distinct1;
      Color? distinct2;
      for (final cand in source.skip(1)) {
        if (distinct1 == null && hueDiff(cand, source[0]) >= 26) {
          distinct1 = cand;
        } else if (distinct1 != null &&
            distinct2 == null &&
            hueDiff(cand, source[0]) >= 26 &&
            hueDiff(cand, distinct1) >= 26) {
          distinct2 = cand;
          break;
        }
      }

      // If the cover is two-tone (e.g. Trench yellow+black), stay strictly in its
      // native hue family using warm golden/amber/bronze depth variations.
      final c1 = distinct1 != null
          ? _liftGlowColor(distinct1, minL: 0.28, maxL: 0.45)
          : _harmonizeAnalogous(
              c0,
              hueShiftDeg: -10,
              lightness: 0.34,
              satScale: 0.94,
            );
      final c2 = distinct2 != null
          ? _liftGlowColor(distinct2, minL: 0.22, maxL: 0.38)
          : _harmonizeAnalogous(
              c0,
              hueShiftDeg: -18,
              lightness: 0.21,
              satScale: 0.80,
            );
      final c3 = _harmonizeAnalogous(
        palette.darkVibrantColor?.color ??
            palette.darkMutedColor?.color ??
            source.last,
        hueShiftDeg: -6,
        lightness: 0.12,
        satScale: 0.62,
      );

      _setPalette([c0, c1, c2, c3]);
    } catch (_) {
      _setPalette(_deriveFallbackPalette(widget.fallbackColor));
    }
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_phase, _paletteAnim]),
        builder: (context, _) {
          final colors = _currentBlendedColors();
          final p = _phase.value * math.pi * 2;
          final w1 = math.sin(p);
          final w2 = math.cos(p);
          final w3 = math.sin(p * 2 + 0.8);
          final w4 = math.cos(p + 2.2);

          return DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-0.9 + 0.65 * w2, -1.0 + 0.35 * w1),
                end: Alignment(0.9 + 0.55 * w1, 1.0 - 0.35 * w2),
                colors: [
                  Color.lerp(colors[3], colors[1], 0.48 + 0.22 * w3)!,
                  colors[3],
                  Color.lerp(colors[3], colors[2], 0.36 + 0.18 * w4)!,
                ],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Blob 1: Primary vivid sweeping aurora
                _AuroraBlob(
                  alignment: Alignment(0.45 + 0.72 * w1, -0.35 + 0.58 * w2),
                  radius: 0.76 + 0.16 * w3,
                  color: colors[0].withValues(
                    alpha: (0.88 * (0.28 + 0.72 * widget.glowIntensity))
                        .clamp(0.0, 0.95),
                  ),
                ),
                // Blob 2: Contrasting secondary glow orbiting across left & center
                _AuroraBlob(
                  alignment: Alignment(-0.55 + 0.68 * w2, -0.05 + 0.62 * w1),
                  radius: 0.72 + 0.15 * math.cos(p * 2),
                  color: colors[1].withValues(
                    alpha: (0.82 * (0.28 + 0.72 * widget.glowIntensity))
                        .clamp(0.0, 0.92),
                  ),
                ),
                // Blob 3: Rich warm/cool accent sweeping lower right -> upper center
                _AuroraBlob(
                  alignment: Alignment(0.25 + 0.72 * w4, 0.52 - 0.58 * w2),
                  radius: 0.74 + 0.14 * w1,
                  color: colors[2].withValues(
                    alpha: (0.78 * (0.28 + 0.72 * widget.glowIntensity))
                        .clamp(0.0, 0.90),
                  ),
                ),
                // Blob 4: Bright breathing pulse drifting across the stage
                _AuroraBlob(
                  alignment: Alignment(-0.08 + 0.64 * w3, 0.22 + 0.54 * w4),
                  radius: 0.62 + 0.18 * w2,
                  color: colors[0].withValues(
                    alpha: ((0.52 + 0.16 * w1) * widget.glowIntensity)
                        .clamp(0.0, 0.78),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ArtworkBacklightGlow extends StatefulWidget {
  final String coverUrl;
  final double size;
  final Color fallbackColor;
  final bool isPlaying;
  final bool reducedMotion;
  final double motionSpeed;
  final double glowIntensity;

  const _ArtworkBacklightGlow({
    required this.coverUrl,
    required this.size,
    required this.fallbackColor,
    required this.isPlaying,
    required this.reducedMotion,
    this.motionSpeed = 0.32,
    this.glowIntensity = 0.70,
  });

  @override
  State<_ArtworkBacklightGlow> createState() => _ArtworkBacklightGlowState();
}

class _ArtworkBacklightGlowState extends State<_ArtworkBacklightGlow>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final ValueNotifier<double> _phase = ValueNotifier<double>(0.0);
  Duration _lastElapsed = Duration.zero;

  double _cycleSecondsForSpeed(double speed) {
    final s = speed.clamp(0.05, 1.0);
    return (16.0 - (s * 10.0)).clamp(6.0, 16.0);
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) {
      final dt = (elapsed - _lastElapsed).inMicroseconds / 1e6;
      _lastElapsed = elapsed;
      if (dt <= 0 || dt > 0.25) return;
      final dur = _cycleSecondsForSpeed(widget.motionSpeed);
      _phase.value = (_phase.value + dt / dur) % 1.0;
    });
    _sync();
  }

  @override
  void didUpdateWidget(covariant _ArtworkBacklightGlow oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying ||
        oldWidget.reducedMotion != widget.reducedMotion ||
        (oldWidget.motionSpeed <= 0.01) != (widget.motionSpeed <= 0.01)) {
      _sync();
    }
  }

  void _sync() {
    final shouldRun = !widget.reducedMotion &&
        widget.isPlaying &&
        widget.motionSpeed > 0.01;
    if (!shouldRun) {
      if (_ticker.isActive) _ticker.stop();
    } else if (!_ticker.isActive) {
      _lastElapsed = Duration.zero;
      _ticker.start();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fallbackGlow = Container(
      width: widget.size,
      height: widget.size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: RadialGradient(
          colors: [
            widget.fallbackColor.withValues(alpha: 0.72),
            widget.fallbackColor.withValues(alpha: 0.0),
          ],
        ),
      ),
    );

    return IgnorePointer(
      child: RepaintBoundary(
        child: AnimatedBuilder(
          animation: _phase,
          builder: (context, child) {
            final t = 0.5 - 0.5 * math.cos(_phase.value * math.pi * 2);
            final scale = widget.isPlaying ? (1.06 + 0.09 * t) : 0.96;
            final baseOpacity = widget.isPlaying ? (0.64 + 0.22 * t) : 0.34;
            final opacity = (baseOpacity * widget.glowIntensity).clamp(0.0, 0.95);
            return Transform.translate(
              offset: Offset(0, widget.isPlaying ? 12 + 4 * t : 6),
              child: Transform.scale(
                scale: scale,
                child: AnimatedOpacity(
                  duration: widget.reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 420),
                  opacity: opacity,
                  child: child,
                ),
              ),
            );
          },
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: widget.coverUrl.isNotEmpty
                ? ColorFiltered(
                    colorFilter: const ColorFilter.matrix(
                      <double>[
                        1.45, -0.22, -0.22, 0, 0,
                        -0.22, 1.45, -0.22, 0, 0,
                        -0.22, -0.22, 1.45, 0, 0,
                        0, 0, 0, 1, 0,
                      ],
                    ),
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(
                        sigmaX: 48,
                        sigmaY: 48,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(30),
                        child: Image.network(
                          widget.coverUrl,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => fallbackGlow,
                        ),
                      ),
                    ),
                  )
                : fallbackGlow,
          ),
        ),
      ),
    );
  }
}

class _AuroraBlob extends StatelessWidget {
  final Alignment alignment;
  final double radius;
  final Color color;

  const _AuroraBlob({
    required this.alignment,
    required this.radius,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: alignment,
          radius: radius,
          colors: [
            color,
            color.withValues(alpha: color.a * 0.46),
            color.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.48, 1.0],
        ),
      ),
    );
  }
}

class _FavoriteButton extends StatelessWidget {
  final Track track;

  const _FavoriteButton({required this.track});

  @override
  Widget build(BuildContext context) {
    final playerProvider = context.watch<PlayerProvider>();
    final initialFavs = playerProvider.playlists
        .where((p) => p.name == 'Favorites')
        .expand((p) => p.trackIds)
        .toList();

    return StreamBuilder<List<String>>(
      stream: playerProvider.favoritesStream,
      initialData: initialFavs,
      builder: (context, snapshot) {
        final isFav = (snapshot.data ?? const []).contains(track.id);
        return AnimatedFavoriteButton(
          isFavorite: isFav,
          onPressed: () => playerProvider.toggleFavorite(track),
        );
      },
    );
  }
}

String _formatPlaybackRate(double rate) {
  final rounded = (rate * 20).round() / 20.0;
  if ((rounded - rounded.roundToDouble()).abs() < 0.001) {
    return '${rounded.toInt()}.0×';
  }
  final s = rounded.toStringAsFixed(2);
  return '${s.endsWith('0') ? s.substring(0, s.length - 1) : s}×';
}

/// Tactile morphing play/pause button inspired by Open UI Apple Music 1397339491.
/// - Scales smoothly on press/release with springy icon morphing.
/// - Respects reduced motion by dropping overshoot and shortening transitions.
class AnimatedMorphPlayPauseButton extends StatefulWidget {
  final bool isPlaying;
  final bool isBuffering;
  final VoidCallback onPressed;

  const AnimatedMorphPlayPauseButton({
    super.key,
    required this.isPlaying,
    this.isBuffering = false,
    required this.onPressed,
  });

  @override
  State<AnimatedMorphPlayPauseButton> createState() =>
      _AnimatedMorphPlayPauseButtonState();
}

class _AnimatedMorphPlayPauseButtonState
    extends State<AnimatedMorphPlayPauseButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reducedMotion ? Duration.zero : const Duration(milliseconds: 220);

    return Semantics(
      button: true,
      label: widget.isPlaying ? 'Pause' : 'Play',
      child: GestureDetector(
        key: const Key('morph_play_pause_button'),
        onTapDown: (_) => setState(() => _pressed = true),
        onTapCancel: () => setState(() => _pressed = false),
        onTapUp: (_) {
          setState(() => _pressed = false);
          widget.onPressed();
        },
        child: AnimatedScale(
          scale: reducedMotion ? 1.0 : (_pressed ? 0.88 : 1.0),
          duration:
              reducedMotion ? Duration.zero : const Duration(milliseconds: 140),
          curve: Curves.easeOutBack,
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: _pressed ? 0.18 : 0.32),
                  blurRadius: _pressed ? 8 : 18,
                  offset: Offset(0, _pressed ? 2 : 6),
                ),
              ],
            ),
            child: Center(
              child: widget.isBuffering
                  ? const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        color: Colors.black,
                        strokeWidth: 2.5,
                      ),
                    )
                  : AnimatedSwitcher(
                      duration: duration,
                      switchInCurve:
                          reducedMotion ? Curves.linear : Curves.easeOutBack,
                      switchOutCurve: Curves.easeInCubic,
                      transitionBuilder: (child, anim) {
                        if (reducedMotion) return child;
                        return ScaleTransition(
                          scale: anim,
                          child: FadeTransition(opacity: anim, child: child),
                        );
                      },
                      child: Icon(
                        widget.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        key: ValueKey(widget.isPlaying),
                        color: Colors.black,
                        size: 38,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet hosting the ruler-style playback speed slider
/// inspired by Open UI Spotify Speed Slider Interaction (1868520227).
class _PlaybackSpeedSheet extends StatefulWidget {
  final double initialRate;
  final ValueChanged<double> onChanged;
  final VoidCallback onCancel;

  const _PlaybackSpeedSheet({
    required this.initialRate,
    required this.onChanged,
    required this.onCancel,
  });

  @override
  State<_PlaybackSpeedSheet> createState() => _PlaybackSpeedSheetState();
}

class _PlaybackSpeedSheetState extends State<_PlaybackSpeedSheet> {
  late double _rate;
  static const List<double> _presets = [0.75, 1.0, 1.25, 1.5, 2.0];

  @override
  void initState() {
    super.initState();
    _rate = widget.initialRate;
  }

  void _applyRate(double value) {
    final snapped = (value.clamp(0.5, 2.0) * 20).round() / 20.0;
    setState(() => _rate = snapped);
    widget.onChanged(snapped);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final modified = (_rate - 1.0).abs() > 0.01;
    final label = _formatPlaybackRate(_rate);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.escape): widget.onCancel,
      },
      child: AppleGlassSheet(
        tintColor: p.accent,
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TextButton(
                  onPressed: widget.onCancel,
                  child: const Text('Cancel'),
                ),
                Text(
                  'Playback speed',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Done'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              label,
              key: const Key('speed_readout'),
              style: TextStyle(
                color: modified ? p.accent : p.textPrimary,
                fontSize: 40,
                fontWeight: FontWeight.w800,
                letterSpacing: -1.0,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 14),
            SpeedRulerSlider(
              rate: _rate,
              onChanged: _applyRate,
              accentColor: p.accent,
              tickColor: p.textTertiary,
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: _presets.map((preset) {
                final selected = (_rate - preset).abs() < 0.01;
                return ChoiceChip(
                  label: Text(
                    _formatPlaybackRate(preset),
                    style: TextStyle(
                      color: selected ? p.onAccent : p.textPrimary,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  selected: selected,
                  selectedColor: p.accent,
                  backgroundColor: p.surfaceSoft,
                  side: BorderSide(color: selected ? p.accent : p.border),
                  onSelected: (_) => _applyRate(preset),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}

/// Custom horizontal ruler-style speed slider (0.5x – 2.0x, step 0.05x)
/// inspired by Open UI Spotify Speed Slider Interaction (1868520227).
class SpeedRulerSlider extends StatefulWidget {
  final double rate;
  final ValueChanged<double> onChanged;
  final Color accentColor;
  final Color tickColor;

  const SpeedRulerSlider({
    super.key,
    required this.rate,
    required this.onChanged,
    this.accentColor = const Color(0xFF4F8CFF),
    this.tickColor = Colors.white54,
  });

  @override
  State<SpeedRulerSlider> createState() => _SpeedRulerSliderState();
}

class _SpeedRulerSliderState extends State<SpeedRulerSlider> {
  static const double _min = 0.5;
  static const double _max = 2.0;
  static const double _step = 0.05;
  static const double _pixelsPerStep = 16.0;

  double? _dragStartRate;
  double? _dragAccumDx;
  bool _isFocused = false;

  void _stepBy(double delta) {
    final next = ((widget.rate + delta).clamp(_min, _max) * 20).round() / 20.0;
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final modified = (widget.rate - 1.0).abs() > 0.01;
    final label = _formatPlaybackRate(widget.rate);

    return Semantics(
      label: 'Playback speed ruler',
      value: label,
      increasedValue:
          _formatPlaybackRate((widget.rate + _step).clamp(_min, _max)),
      decreasedValue:
          _formatPlaybackRate((widget.rate - _step).clamp(_min, _max)),
      onIncrease: () => _stepBy(_step),
      onDecrease: () => _stepBy(-_step),
      child: Focus(
        onFocusChange: (f) => setState(() => _isFocused = f),
        onKeyEvent: (_, event) {
          if (event is! KeyDownEvent) return KeyEventResult.ignored;
          final shift = HardwareKeyboard.instance.isShiftPressed;
          final delta = shift ? 0.25 : _step;
          if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
            _stepBy(delta);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
            _stepBy(-delta);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.home) {
            widget.onChanged(_min);
            return KeyEventResult.handled;
          }
          if (event.logicalKey == LogicalKeyboardKey.end) {
            widget.onChanged(_max);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          key: const Key('speed_ruler_track'),
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: (_) {
            _dragStartRate = widget.rate;
            _dragAccumDx = 0.0;
          },
          onHorizontalDragUpdate: (d) {
            if (_dragStartRate == null) return;
            _dragAccumDx = (_dragAccumDx ?? 0.0) + d.delta.dx;
            // Drag left increases speed (scrolls ruler toward higher values)
            final stepsDelta = -(_dragAccumDx! / _pixelsPerStep);
            final raw = _dragStartRate! + stepsDelta * _step;
            final snapped = (raw.clamp(_min, _max) * 20).round() / 20.0;
            if ((snapped - widget.rate).abs() > 0.001) {
              widget.onChanged(snapped);
            }
          },
          onHorizontalDragEnd: (_) {
            _dragStartRate = null;
            _dragAccumDx = null;
          },
          onHorizontalDragCancel: () {
            if (_dragStartRate != null) {
              widget.onChanged(_dragStartRate!);
            }
            _dragStartRate = null;
            _dragAccumDx = null;
          },
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 160),
            height: 64,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(OasisRadii.md),
              border: (_isFocused &&
                      FocusManager.instance.highlightMode ==
                          FocusHighlightMode.traditional)
                  ? Border.all(color: widget.accentColor, width: 1.5)
                  : null,
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(OasisRadii.md),
              child: CustomPaint(
                painter: _SpeedRulerPainter(
                  rate: widget.rate,
                  min: _min,
                  max: _max,
                  step: _step,
                  pixelsPerStep: _pixelsPerStep,
                  indicatorColor: modified ? widget.accentColor : widget.tickColor,
                  tickColor: widget.tickColor,
                ),
                size: Size.infinite,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeedRulerPainter extends CustomPainter {
  final double rate;
  final double min;
  final double max;
  final double step;
  final double pixelsPerStep;
  final Color indicatorColor;
  final Color tickColor;

  _SpeedRulerPainter({
    required this.rate,
    required this.min,
    required this.max,
    required this.step,
    required this.pixelsPerStep,
    required this.indicatorColor,
    required this.tickColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final totalSteps = ((max - min) / step).round();

    for (var i = 0; i <= totalSteps; i++) {
      final tickRate = min + i * step;
      final dx = centerX + ((tickRate - rate) / step) * pixelsPerStep;
      if (dx < -4 || dx > size.width + 4) continue;

      final distNorm = (dx - centerX).abs() / (size.width / 2);
      final fade = (1.0 - distNorm * 0.85).clamp(0.12, 1.0);
      final isMajor = ((tickRate * 4).round() - tickRate * 4).abs() < 0.01;
      final isNormal = (tickRate - 1.0).abs() < 0.01;

      final height = isNormal ? 30.0 : (isMajor ? 22.0 : 12.0);
      final paint = Paint()
        ..color = (isNormal ? indicatorColor : tickColor).withValues(alpha: fade)
        ..strokeWidth = isNormal ? 2.5 : (isMajor ? 1.8 : 1.2)
        ..strokeCap = StrokeCap.round;

      final top = (size.height - height) / 2;
      canvas.drawLine(Offset(dx, top), Offset(dx, top + height), paint);
    }

    // Center anchor marker
    final needle = Paint()
      ..color = indicatorColor
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(centerX, 6),
      Offset(centerX, size.height - 6),
      needle,
    );
  }

  @override
  bool shouldRepaint(covariant _SpeedRulerPainter oldDelegate) {
    return oldDelegate.rate != rate ||
        oldDelegate.indicatorColor != indicatorColor ||
        oldDelegate.tickColor != tickColor;
  }
}

String _formatSleepRemaining(Duration d) {
  final mins = d.inMinutes.toString().padLeft(2, '0');
  final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$mins:$secs';
}

void _showSleepTimerSheet(BuildContext context, PlayerProvider player) {
  final p = context.oasis;
  final presets = <({String label, Duration? duration, bool endOfTrack})>[
    (label: 'Off', duration: null, endOfTrack: false),
    (label: '5 min', duration: const Duration(minutes: 5), endOfTrack: false),
    (label: '15 min', duration: const Duration(minutes: 15), endOfTrack: false),
    (label: '30 min', duration: const Duration(minutes: 30), endOfTrack: false),
    (label: '45 min', duration: const Duration(minutes: 45), endOfTrack: false),
    (label: '60 min', duration: const Duration(minutes: 60), endOfTrack: false),
    (label: 'End of track', duration: null, endOfTrack: true),
  ];

  showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Consumer<PlayerProvider>(
      builder: (_, pp, __) => AppleGlassSheet(
        tintColor: p.accent,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            Row(
              children: [
                Icon(Icons.bedtime_rounded, color: p.accent, size: 20),
                const SizedBox(width: 8),
                Text(
                  'Sleep timer',
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                if (pp.sleepRemaining != null)
                  Text(
                    _formatSleepRemaining(pp.sleepRemaining!),
                    style: TextStyle(
                      color: p.accent,
                      fontWeight: FontWeight.w700,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  )
                else if (pp.sleepAtTrackEnd)
                  Text(
                    'After track',
                    style: TextStyle(
                      color: p.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Audio gently fades out during the last 10 seconds.',
              style: OasisText.caption.copyWith(color: p.textTertiary),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: presets.map((preset) {
                final isOff = preset.duration == null && !preset.endOfTrack;
                final selected = isOff
                    ? !pp.isSleepTimerActive
                    : (preset.endOfTrack
                        ? pp.sleepAtTrackEnd
                        : (pp.sleepRemaining != null &&
                            (pp.sleepRemaining!.inMinutes -
                                        preset.duration!.inMinutes)
                                    .abs() <=
                                1 &&
                            pp.sleepRemaining! <= preset.duration!));
                return ChoiceChip(
                  label: Text(
                    preset.label,
                    style: TextStyle(
                      color: selected ? p.onAccent : p.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  selected: selected,
                  selectedColor: p.accent,
                  backgroundColor: p.surfaceSoft,
                  side: BorderSide(color: selected ? p.accent : p.border),
                  onSelected: (_) {
                    pp.setSleepTimer(
                      preset.duration,
                      endOfTrack: preset.endOfTrack,
                    );
                    Navigator.pop(ctx);
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Apple Music 1136715592-inspired inline queue stage:
/// shrinks the album cover into a crisp top-left mini-header while the
/// reorderable Up Next queue takes center stage over the blurred backdrop.
class _InlineQueuePanel extends StatelessWidget {
  final PlayerProvider player;
  final Track track;
  final String resolvedCover;
  final Color accentColor;
  final VoidCallback onCollapse;
  final bool compactDesktop;

  const _InlineQueuePanel({
    super.key,
    required this.player,
    required this.track,
    required this.resolvedCover,
    required this.accentColor,
    required this.onCollapse,
    this.compactDesktop = false,
  });

  @override
  Widget build(BuildContext context) {
    final queue = player.currentQueue;
    return Padding(
      padding: compactDesktop
          ? const EdgeInsets.fromLTRB(18, 0, 10, 0)
          : const EdgeInsets.fromLTRB(20, 6, 20, 10),
      child: Column(
        children: [
          if (!compactDesktop) ...[
            // Compact morphed mini-header (tap to restore full artwork)
            Material(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onCollapse,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      OasisArtwork(
                        url: resolvedCover,
                        size: 48,
                        radius: 10,
                        fallbackColor: accentColor,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      AnimatedFavoriteButton(
                        isFavorite: player.isFavorite(track),
                        onPressed: () => player.toggleFavorite(track),
                        circularSurface: true,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
          Row(
            children: [
              Text(
                'UP NEXT · ${queue.length}',
                style: const TextStyle(
                  color: Colors.white60,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              if (queue.length > 1)
                TextButton(
                  onPressed: player.clearQueue,
                  child: const Text(
                    'Clear',
                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Expanded(
            child: queue.isEmpty
                ? const Center(
                    child: Text(
                      'Queue is empty',
                      style: TextStyle(color: Colors.white54),
                    ),
                  )
                : ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (rect) => const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.white,
                        Colors.white,
                        Colors.transparent,
                      ],
                      stops: [0.0, 0.90, 1.0],
                    ).createShader(rect),
                    child: ScrollConfiguration(
                      behavior: ScrollConfiguration.of(context).copyWith(
                        scrollbars: false,
                      ),
                      child: ReorderableListView.builder(
                        padding: EdgeInsets.only(
                          bottom: compactDesktop ? 24 : 8,
                        ),
                        itemCount: queue.length,
                        onReorder: player.moveQueueItem,
                        proxyDecorator: (child, _, __) => Material(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          child: child,
                        ),
                        itemBuilder: (_, i) {
                      final t = queue[i];
                      final isCur = player.currentTrack?.id == t.id;
                      return Material(
                        key: ValueKey('inline_q_${t.id}_$i'),
                        color: isCur
                            ? Colors.white.withValues(alpha: 0.12)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        child: ListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          leading: OasisArtwork(
                            url: t.albumCover,
                            size: 40,
                            radius: 8,
                            fallbackColor: accentColor,
                          ),
                          title: Text(
                            t.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: isCur ? Colors.white : Colors.white70,
                              fontWeight:
                                  isCur ? FontWeight.w700 : FontWeight.w500,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: Text(
                            t.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                          onTap: () => player.play(t, playlist: queue),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Remove',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(
                                  Icons.close_rounded,
                                  color: Colors.white54,
                                  size: 16,
                                ),
                                onPressed: () => player.removeFromQueue(i),
                              ),
                              ReorderableDragStartListener(
                                index: i,
                                child: const Icon(
                                  Icons.drag_handle_rounded,
                                  color: Colors.white54,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _DesktopStageTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final bool compact;
  final VoidCallback onTap;

  const _DesktopStageTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    this.compact = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(OasisRadii.pill),
        onTap: onTap,
        child: AnimatedContainer(
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 10 : 14,
            vertical: compact ? 6 : 8,
          ),
          decoration: BoxDecoration(
            color: selected
                ? Colors.white.withValues(alpha: 0.22)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(OasisRadii.pill),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: compact ? 15 : 16,
                color: selected ? Colors.white : Colors.white60,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: selected ? Colors.white : Colors.white60,
                  fontSize: compact ? 11.5 : 13,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
