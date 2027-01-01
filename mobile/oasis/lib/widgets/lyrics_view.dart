import 'package:flutter/material.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/services/lyrics_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';

/// Apple Music-style live synchronized lyrics panel powered by LRCLIB.
/// Supports tap-to-seek, smooth active-line focus, manual scroll pause, and offline caching.
class LyricsView extends StatefulWidget {
  final Track track;
  final PlayerProvider player;
  final Color accentColor;
  final VoidCallback? onClose;
  final bool compact;

  const LyricsView({
    super.key,
    required this.track,
    required this.player,
    required this.accentColor,
    this.onClose,
    this.compact = false,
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
        alignment: 0.22,
        duration: reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
      return;
    }
    // Fallback when jumping far across unmounted lines: jump near target, then align precisely.
    final approxExtent = widget.compact ? 54.0 : 62.0;
    final viewport = _scrollController.position.viewportDimension;
    final target = (index * approxExtent - viewport * 0.22).clamp(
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
          alignment: 0.22,
          duration: reducedMotion
              ? Duration.zero
              : const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.24),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 10, 6),
            child: Row(
              children: [
                const Icon(
                  Icons.lyrics_rounded,
                  color: Colors.white70,
                  size: 18,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Lyrics',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                    ),
                  ),
                ),
                if (_result?.hasSynced == true)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: widget.accentColor.withValues(alpha: 0.26),
                      borderRadius: BorderRadius.circular(OasisRadii.pill),
                    ),
                    child: const Text(
                      'SYNCED',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ),
                IconButton(
                  tooltip: 'Refresh lyrics',
                  icon: const Icon(
                    Icons.refresh_rounded,
                    color: Colors.white70,
                    size: 19,
                  ),
                  onPressed: _loading ? null : () => _load(forceRefresh: true),
                ),
                if (widget.onClose != null)
                  IconButton(
                    tooltip: 'Close lyrics',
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
                        : _result!.hasSynced
                            ? _buildSyncedList(reducedMotion)
                            : _buildPlainText(),
          ),
        ],
      ),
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
                  20,
                  widget.compact ? 28 : 48,
                  20,
                  widget.compact ? 80 : 120,
                ),
                itemCount: lines.length,
                itemBuilder: (context, idx) {
                  final line = lines[idx];
                  final isActive = idx == _activeIndex;
                  final isPast = _activeIndex >= 0 && idx < _activeIndex;
                  return InkWell(
                    key: _lineKeys.putIfAbsent(idx, GlobalKey.new),
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() => _userScrolling = false);
                      widget.player.seek(line.timestamp);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 9,
                        horizontal: 6,
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        curve: Curves.easeOutCubic,
                        style: TextStyle(
                          fontFamily: 'Manrope',
                          color: isActive
                              ? Colors.white
                              : (isPast
                                  ? Colors.white.withValues(alpha: 0.42)
                                  : Colors.white.withValues(alpha: 0.56)),
                          fontSize: isActive
                              ? (widget.compact ? 20 : 23)
                              : (widget.compact ? 17 : 19),
                          fontWeight:
                              isActive ? FontWeight.w800 : FontWeight.w600,
                          height: 1.32,
                          letterSpacing: isActive ? -0.35 : -0.1,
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
                bottom: 14,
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
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 48),
      child: Text(
        _result!.plainLyrics,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.88),
          fontSize: widget.compact ? 16 : 18,
          fontWeight: FontWeight.w600,
          height: 1.55,
        ),
      ),
    );
  }
}
