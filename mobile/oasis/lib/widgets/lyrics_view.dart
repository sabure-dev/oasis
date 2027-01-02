import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/services/lyrics_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/lyric_quote_card_sheet.dart';

/// Borderless Apple Music-style live synchronized lyrics panel powered by LRCLIB.
/// Floats directly over the blurred album-art backdrop with soft top/bottom edge fade,
/// tap-to-seek, long-press to copy a lyric line, and font-size toggle.
class LyricsView extends StatefulWidget {
  final Track track;
  final PlayerProvider player;
  final Color accentColor;
  final VoidCallback? onClose;
  final bool compact;
  final bool showHeader;
  final double? fontScaleOverride;
  final int refreshSignal;
  final double activeAlignment;
  final double? topPadding;
  final double? bottomPadding;

  const LyricsView({
    super.key,
    required this.track,
    required this.player,
    required this.accentColor,
    this.onClose,
    this.compact = false,
    this.showHeader = true,
    this.fontScaleOverride,
    this.refreshSignal = 0,
    this.activeAlignment = 0.24,
    this.topPadding,
    this.bottomPadding,
  });

  @override
  State<LyricsView> createState() => _LyricsViewState();
}

class _LyricsViewState extends State<LyricsView> {
  final ScrollController _scrollController = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  LyricsResult? _result;
  bool _loading = true;
  String? _loadedTrackId;
  int _activeIndex = -1;
  bool _userScrolling = false;
  double _fontScale = 1.0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id) {
      _load();
    } else if (oldWidget.refreshSignal != widget.refreshSignal) {
      _load(forceRefresh: true);
    }
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    final targetId = widget.track.id;
    setState(() {
      _loading = true;
      _activeIndex = -1;
      _userScrolling = false;
      _lineKeys.clear();
      if (_loadedTrackId != targetId) _result = null;
    });
    final res = await LyricsService.instance.getLyricsForTrack(
      widget.track,
      store: widget.player.store,
      forceRefresh: forceRefresh,
    );
    if (!mounted || widget.track.id != targetId) return;
    setState(() {
      _result = res;
      _loadedTrackId = targetId;
      _loading = false;
    });
  }

  int _findActiveIndex(List<LyricLine> lines, Duration position) {
    if (lines.isEmpty) return -1;
    var idx = -1;
    for (var i = 0; i < lines.length; i++) {
      if (position + const Duration(milliseconds: 220) >= lines[i].timestamp) {
        idx = i;
      } else {
        break;
      }
    }
    return idx;
  }

  void _scrollToLine(int index) {
    if (_userScrolling || !_scrollController.hasClients || index < 0) return;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final ctx = _lineKeys[index]?.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        alignment: widget.activeAlignment,
        duration: reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    final approxExtent = widget.compact ? 58.0 : 72.0;
    final viewport = _scrollController.position.viewportDimension;
    final target = (index * approxExtent - viewport * widget.activeAlignment)
        .clamp(
      0.0,
      _scrollController.position.maxScrollExtent,
    );
    _scrollController.jumpTo(target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _userScrolling) return;
      final mountedCtx = _lineKeys[index]?.currentContext;
      if (mountedCtx != null) {
        Scrollable.ensureVisible(
          mountedCtx,
          alignment: widget.activeAlignment,
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _openQuoteCard(List<String> lines, int initialIndex) {
    if (lines.isEmpty) return;
    LyricQuoteCardSheet.show(
      context,
      track: widget.track,
      allLines: lines,
      initialIndex: initialIndex,
      accentColor: widget.accentColor,
    );
  }

  void _cycleFontSize() {
    setState(() {
      if (_fontScale < 1.1) {
        _fontScale = 1.18;
      } else if (_fontScale < 1.25) {
        _fontScale = 0.88;
      } else {
        _fontScale = 1.0;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    // Completely transparent — floats straight over the blurred artwork backdrop.
    return Column(
      children: [
        if (widget.showHeader)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 6, 4),
            child: Row(
              children: [
                const Spacer(),
                if (_result?.hasSynced == true)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    margin: const EdgeInsets.only(right: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(OasisRadii.pill),
                    ),
                    child: const Text(
                      'SYNCED',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Text size',
                  constraints: const BoxConstraints(
                    minWidth: 34,
                    minHeight: 34,
                  ),
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.text_fields_rounded,
                    color: Colors.white60,
                    size: 18,
                  ),
                  onPressed: _cycleFontSize,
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
                    color: Colors.white60,
                    size: 19,
                  ),
                  onPressed: _loading ? null : () => _load(forceRefresh: true),
                ),
                if (widget.onClose != null)
                  IconButton(
                    tooltip: 'Close lyrics',
                    constraints: const BoxConstraints(
                      minWidth: 34,
                      minHeight: 34,
                    ),
                    padding: EdgeInsets.zero,
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white70,
                      size: 20,
                    ),
                    onPressed: widget.onClose,
                  ),
              ],
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(color: Colors.white70),
                )
              : _result == null || _result!.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.music_note_outlined,
                              color: Colors.white38,
                              size: 38,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No lyrics found for "${widget.track.title}"',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextButton.icon(
                              onPressed: () => _load(forceRefresh: true),
                              icon: const Icon(
                                Icons.refresh_rounded,
                                color: Colors.white,
                                size: 17,
                              ),
                              label: const Text(
                                'Try again',
                                style: TextStyle(color: Colors.white),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _result!.instrumental
                      ? const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.graphic_eq_rounded,
                                color: Colors.white70,
                                size: 40,
                              ),
                              SizedBox(height: 10),
                              Text(
                                'Instrumental',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        )
                      : ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (rect) => LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: const [
                              Colors.transparent,
                              Colors.white,
                              Colors.white,
                              Colors.transparent,
                            ],
                            stops: widget.showHeader
                                ? const [0.0, 0.08, 0.84, 1.0]
                                : const [0.0, 0.08, 0.88, 1.0],
                          ).createShader(rect),
                          child: ScrollConfiguration(
                            behavior: ScrollConfiguration.of(context).copyWith(
                              scrollbars: false,
                            ),
                            child: _result!.hasSynced
                                ? _buildSyncedList(reducedMotion)
                                : _buildPlainText(),
                          ),
                        ),
        ),
      ],
    );
  }

  Widget _buildSyncedList(bool reducedMotion) {
    final lines = _result!.syncedLines;
    return StreamBuilder<Duration>(
      stream: widget.player.positionStream,
      initialData: widget.player.currentPosition,
      builder: (context, snapshot) {
        final pos = snapshot.data ?? Duration.zero;
        final nextIdx = _findActiveIndex(lines, pos);
        if (nextIdx != _activeIndex) {
          _activeIndex = nextIdx;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _scrollToLine(nextIdx);
          });
        }
        return Stack(
          children: [
            NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n is ScrollStartNotification && n.dragDetails != null) {
                  if (!_userScrolling) {
                    setState(() => _userScrolling = true);
                  }
                }
                return false;
              },
              child: ListView.builder(
                controller: _scrollController,
                padding: EdgeInsets.fromLTRB(
                  18,
                  widget.topPadding ?? (widget.compact ? 36 : 42),
                  18,
                  widget.bottomPadding ?? (widget.compact ? 96 : 148),
                ),
                itemCount: lines.length,
                itemBuilder: (context, idx) {
                  final line = lines[idx];
                  final isActive = idx == _activeIndex;
                  final isPast = _activeIndex >= 0 && idx < _activeIndex;
                  final baseActive = widget.compact ? 23.0 : 30.0;
                  final baseInactive = widget.compact ? 18.0 : 23.0;
                  final scale = widget.fontScaleOverride ?? _fontScale;

                  return InkWell(
                    key: _lineKeys.putIfAbsent(idx, GlobalKey.new),
                    borderRadius: BorderRadius.circular(12),
                    hoverColor: Colors.white.withValues(alpha: 0.06),
                    onTap: () {
                      setState(() => _userScrolling = false);
                      widget.player.seek(line.timestamp);
                    },
                    onLongPress: () => _openQuoteCard(
                      [for (final l in lines) l.text],
                      idx,
                    ),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        vertical: widget.compact ? 11 : 12,
                        horizontal: 6,
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 260),
                        curve: Curves.easeOutCubic,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          color: isActive
                              ? Colors.white
                              : (isPast
                                  ? Colors.white.withValues(alpha: 0.30)
                                  : Colors.white.withValues(alpha: 0.46)),
                          fontSize:
                              (isActive ? baseActive : baseInactive) * scale,
                          fontWeight:
                              isActive ? FontWeight.w800 : FontWeight.w700,
                          height: 1.24,
                          letterSpacing: isActive ? -0.5 : -0.2,
                          shadows: isActive
                              ? [
                                  Shadow(
                                    color: Colors.white.withValues(alpha: 0.28),
                                    blurRadius: 20,
                                  ),
                                ]
                              : null,
                        ),
                        child: Text(line.text),
                      ),
                    ),
                  );
                },
              ),
            ),
            if (_userScrolling)
              Positioned(
                bottom: widget.showHeader ? 18 : 66,
                right: 16,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.22),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OasisRadii.pill),
                    ),
                  ),
                  onPressed: () {
                    setState(() => _userScrolling = false);
                    _scrollToLine(_activeIndex);
                  },
                  icon: const Icon(Icons.my_location_rounded, size: 15),
                  label: const Text(
                    'Sync',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildPlainText() {
    final scale = widget.fontScaleOverride ?? _fontScale;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        22,
        widget.topPadding ?? 28,
        22,
        widget.bottomPadding ?? (widget.showHeader ? 72 : 120),
      ),
      child: GestureDetector(
        onLongPress: () {
          final plainLines = _result!.plainLyrics
              .split('\n')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList();
          if (plainLines.isNotEmpty) {
            _openQuoteCard(plainLines, 0);
          } else {
            Clipboard.setData(ClipboardData(text: _result!.plainLyrics));
          }
        },
        child: Text(
          _result!.plainLyrics,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.88),
            fontSize: (widget.compact ? 17 : 20) * scale,
            fontWeight: FontWeight.w600,
            height: 1.55,
          ),
        ),
      ),
    );
  }
}
