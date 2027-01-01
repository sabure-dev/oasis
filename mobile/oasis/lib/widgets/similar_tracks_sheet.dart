import 'package:flutter/material.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:provider/provider.dart';

/// Finds similar tracks from Internet Archive based on the seed track's artist
/// and title keywords, letting users play all, queue all, or cherry-pick tracks.
class SimilarTracksSheet extends StatefulWidget {
  final Track seed;

  const SimilarTracksSheet({super.key, required this.seed});

  static Future<void> show(BuildContext context, Track seed) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SimilarTracksSheet(seed: seed),
    );
  }

  @override
  State<SimilarTracksSheet> createState() => _SimilarTracksSheetState();
}

class _SimilarTracksSheetState extends State<SimilarTracksSheet> {
  List<Track> _results = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadSimilar();
  }

  String _extractKeyword(String text) {
    final cleaned = text
        .toLowerCase()
        .replaceAll(RegExp(r'\.(mp3|flac|wav|m4a|ogg)$'), '')
        .replaceAll(RegExp(r'[^a-zа-яё0-9\s]'), ' ');
    const stop = {
      'the',
      'and',
      'for',
      'with',
      'from',
      'live',
      'mix',
      'album',
      'track',
      'feat',
      'remix',
      'version',
      'radio',
      'edit',
      'official',
      'audio',
      'unknown',
      'artist',
    };
    final words = cleaned
        .split(RegExp(r'\s+'))
        .where((w) => w.length >= 4 && !stop.contains(w))
        .toList();
    return words.take(2).join(' ');
  }

  Future<void> _loadSimilar() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ApiService.instance;
      final seen = <String>{widget.seed.id};
      final collected = <Track>[];

      void addUnique(List<Track> items) {
        for (final t in items) {
          if (t.id == widget.seed.id) continue;
          if (t.title.toLowerCase() == widget.seed.title.toLowerCase() &&
              t.artist.toLowerCase() == widget.seed.artist.toLowerCase()) {
            continue;
          }
          if (seen.add(t.id)) {
            collected.add(t);
          }
        }
      }

      final artist = widget.seed.artist.trim();
      if (artist.isNotEmpty &&
          artist.toLowerCase() != 'unknown' &&
          artist.toLowerCase() != 'internet archive') {
        final byArtist = await api.search(
          artist,
          limit: 14,
          musicOnly: true,
          sort: 'downloads desc',
        );
        addUnique(byArtist);
      }

      if (collected.length < 10) {
        final kw = _extractKeyword('${widget.seed.album} ${widget.seed.title}');
        if (kw.isNotEmpty) {
          final byKw = await api.search(
            kw,
            limit: 14,
            musicOnly: true,
            sort: 'downloads desc',
          );
          addUnique(byKw);
        }
      }

      if (!mounted) return;
      setState(() {
        _results = collected.take(20).toList();
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      builder: (_, scrollController) => AppleGlassSheet(
        tintColor: p.accent,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
              child: Row(
                children: [
                  OasisArtwork(
                    url: widget.seed.albumCover,
                    size: 48,
                    radius: OasisRadii.sm,
                    fallbackColor: p.accent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Similar tracks',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Based on ${widget.seed.title} · ${widget.seed.artist}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: OasisText.caption
                              .copyWith(color: p.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (!_loading && _results.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: p.accent,
                          foregroundColor: p.onAccent,
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(OasisRadii.pill),
                          ),
                        ),
                        onPressed: () {
                          player.play(_results.first, playlist: _results);
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        label: const Text(
                          'Play all',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: p.textPrimary,
                          backgroundColor: p.surfaceSoft,
                          side: BorderSide(color: p.border),
                          shape: RoundedRectangleBorder(
                            borderRadius:
                                BorderRadius.circular(OasisRadii.pill),
                          ),
                        ),
                        onPressed: () {
                          final added = player.addTracksToQueue(_results);
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context)
                            ..clearSnackBars()
                            ..showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Added $added similar tracks to queue',
                                ),
                              ),
                            );
                        },
                        icon: const Icon(Icons.queue_music_rounded, size: 18),
                        label: const Text(
                          'Queue all',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Divider(color: p.border, height: 1),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.wifi_off_rounded,
                                  size: 36,
                                  color: p.textTertiary,
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  _error!,
                                  textAlign: TextAlign.center,
                                  style: OasisText.subtitle
                                      .copyWith(color: p.textSecondary),
                                ),
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: _loadSimilar,
                                  icon: const Icon(
                                    Icons.refresh_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Retry'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : _results.isEmpty
                          ? Center(
                              child: Text(
                                'No similar tracks found right now',
                                style: OasisText.subtitle
                                    .copyWith(color: p.textSecondary),
                              ),
                            )
                          : ListView.builder(
                              controller: scrollController,
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                8,
                                12,
                                28,
                              ),
                              itemCount: _results.length,
                              itemBuilder: (_, idx) {
                                final track = _results[idx];
                                final isCur =
                                    player.currentTrack?.id == track.id;
                                return TrackTile(
                                  track: track,
                                  isCurrent: isCur,
                                  isPlaying: isCur && player.isPlaying,
                                  onTap: () =>
                                      player.play(track, playlist: _results),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      AnimatedFavoriteButton(
                                        isFavorite: player.isFavorite(track),
                                        onPressed: () =>
                                            player.toggleFavorite(track),
                                        size: 19,
                                      ),
                                      IconButton(
                                        tooltip: 'Play next',
                                        constraints: const BoxConstraints(
                                          minWidth: 32,
                                          minHeight: 32,
                                        ),
                                        padding: const EdgeInsets.all(4),
                                        visualDensity: VisualDensity.compact,
                                        icon: Icon(
                                          Icons.playlist_play_rounded,
                                          color: p.textTertiary,
                                          size: 19,
                                        ),
                                        onPressed: () {
                                          player.playNextInQueue(track);
                                          ScaffoldMessenger.of(context)
                                            ..clearSnackBars()
                                            ..showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Queued "${track.title}" next',
                                                ),
                                              ),
                                            );
                                        },
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
