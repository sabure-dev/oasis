import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/artist_sheet.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:provider/provider.dart';

/// Unified Apple Music-style frosted album modal sheet used across Home, Search, and Library.
class AlbumTracklistSheet extends StatefulWidget {
  final String title;
  final String artist;
  final String coverUrl;
  final String identifier;
  final String releaseDate;
  final List<Track> fallbackTracks;

  const AlbumTracklistSheet({
    super.key,
    required this.title,
    required this.artist,
    required this.coverUrl,
    required this.identifier,
    this.releaseDate = '',
    this.fallbackTracks = const [],
  });

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String artist,
    required String coverUrl,
    required String identifier,
    String releaseDate = '',
    List<Track> fallbackTracks = const [],
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AlbumTracklistSheet(
        title: title,
        artist: artist,
        coverUrl: coverUrl,
        identifier: identifier,
        releaseDate: releaseDate,
        fallbackTracks: fallbackTracks,
      ),
    );
  }

  @override
  State<AlbumTracklistSheet> createState() => _AlbumTracklistSheetState();
}

class _AlbumTracklistSheetState extends State<AlbumTracklistSheet> {
  late Future<List<Track>> _tracksFuture;

  @override
  void initState() {
    super.initState();
    _tracksFuture = ApiService.instance.getItemTracks(widget.identifier);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final title = widget.title;
    final artist = widget.artist;
    final coverUrl = widget.coverUrl;
    final identifier = widget.identifier;
    final releaseDate = widget.releaseDate;
    final fallbackTracks = widget.fallbackTracks;

    return DraggableScrollableSheet(
      initialChildSize: 0.76,
      minChildSize: 0.45,
      maxChildSize: 0.94,
      builder: (_, scrollController) {
        return AppleGlassSheet(
          tintColor: p.accent,
          child: FutureBuilder<List<Track>>(
            future: _tracksFuture,
            builder: (context, snapshot) {
              final tracks = snapshot.data ?? fallbackTracks;
              return Column(
                children: [
                  // Apple Music Hero Header
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: [
                              BoxShadow(
                                color: p.shadow,
                                blurRadius: 20,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: OasisArtwork(
                            url: coverUrl,
                            size: 92,
                            radius: 16,
                            fallbackColor: p.accent,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: p.textPrimary,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 19,
                                  letterSpacing: -0.35,
                                  height: 1.15,
                                ),
                              ),
                              const SizedBox(height: 5),
                              GestureDetector(
                                onTap: artist.trim().isEmpty
                                    ? null
                                    : () => ArtistSheet.show(
                                          context,
                                          artistName: artist,
                                          coverUrl: coverUrl,
                                          fallbackTracks: tracks,
                                        ),
                                child: MouseRegion(
                                  cursor: artist.trim().isEmpty
                                      ? SystemMouseCursors.basic
                                      : SystemMouseCursors.click,
                                  child: Text(
                                    [
                                      if (artist.isNotEmpty) artist,
                                      if (releaseDate.isNotEmpty) releaseDate,
                                    ].join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OasisText.subtitle
                                        .copyWith(color: p.accent),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Consumer<PlayerProvider>(
                                builder: (context, player, _) {
                                  final albumSaved = player.isAlbumSaved(
                                    identifier: identifier,
                                    title: title,
                                    artist: artist,
                                  );
                                  final artistSaved =
                                      player.isArtistSaved(artist);
                                  return Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      _SheetPill(
                                        label: albumSaved ? 'Saved' : 'Save',
                                        icon: albumSaved
                                            ? Icons.bookmark_rounded
                                            : Icons.bookmark_border_rounded,
                                        active: albumSaved,
                                        onTap: () => player.toggleSaveAlbum(
                                          title: title,
                                          artist: artist,
                                          coverUrl: coverUrl,
                                          identifier: identifier,
                                          tracks: tracks,
                                        ),
                                      ),
                                      if (artist.trim().isNotEmpty)
                                        _SheetPill(
                                          label: artistSaved
                                              ? 'Artist saved'
                                              : 'Save artist',
                                          icon: artistSaved
                                              ? Icons.person_rounded
                                              : Icons.person_add_alt_rounded,
                                          active: artistSaved,
                                          onTap: () => player.toggleSaveArtist(
                                            name: artist,
                                            coverUrl: coverUrl,
                                            tracks: tracks,
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (tracks.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
                      child: Consumer<PlayerProvider>(
                        builder: (context, player, _) {
                          final curId = player.currentTrack?.id;
                          final isActiveHere =
                              curId != null && tracks.any((t) => t.id == curId);
                          final isPlayingHere =
                              isActiveHere && player.isPlaying;
                          return Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: p.accent,
                                    foregroundColor: p.onAccent,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: () {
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
                                  icon: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 180),
                                    child: Icon(
                                      isPlayingHere
                                          ? Icons.pause_rounded
                                          : Icons.play_arrow_rounded,
                                      key: ValueKey(isPlayingHere),
                                      size: 20,
                                    ),
                                  ),
                                  label: Text(
                                    isPlayingHere
                                        ? 'Pause'
                                        : (isActiveHere ? 'Resume' : 'Play'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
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
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 12,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                  ),
                                  onPressed: () {
                                    if (!player.isShuffle) {
                                      player.toggleShuffle();
                                    }
                                    final start = tracks[
                                        math.Random().nextInt(tracks.length)];
                                    player.play(
                                      start,
                                      playlist: tracks,
                                    );
                                  },
                                  icon: const Icon(
                                    Icons.shuffle_rounded,
                                    size: 18,
                                  ),
                                  label: const Text(
                                    'Shuffle',
                                    style:
                                        TextStyle(fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  Divider(color: p.border, height: 1),
                  Expanded(
                    child: snapshot.connectionState == ConnectionState.waiting &&
                            tracks.isEmpty
                        ? const Center(child: CircularProgressIndicator())
                        : snapshot.hasError && tracks.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.wifi_off_rounded,
                                        color: p.textTertiary,
                                        size: 34,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        'Cannot load tracks right now (offline)',
                                        textAlign: TextAlign.center,
                                        style: OasisText.subtitle
                                            .copyWith(color: p.textSecondary),
                                      ),
                                      const SizedBox(height: 10),
                                      OutlinedButton.icon(
                                        onPressed: () => setState(() {
                                          _tracksFuture = ApiService.instance
                                              .getItemTracks(identifier);
                                        }),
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
                            : tracks.isEmpty
                                ? Center(
                                    child: Text(
                                      'No playable MP3 files found',
                                      style: OasisText.subtitle
                                          .copyWith(color: p.textSecondary),
                                    ),
                                  )
                                : ListView.builder(
                                    controller: scrollController,
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      10,
                                      12,
                                      28,
                                    ),
                                    itemCount: tracks.length,
                                    itemBuilder: (_, idx) {
                                      final track = tracks[idx];
                                      final player =
                                          context.watch<PlayerProvider>();
                                      final isCur =
                                          player.currentTrack?.id == track.id;
                                      return TrackTile(
                                        track: track,
                                        trackNumber: idx + 1,
                                        isCurrent: isCur,
                                        isPlaying: isCur && player.isPlaying,
                                        subtitle:
                                            '${track.artist} · ${track.formattedDuration}',
                                        onTap: () => player.play(
                                          track,
                                          playlist: tracks,
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            AnimatedFavoriteButton(
                                              isFavorite:
                                                  player.isFavorite(track),
                                              onPressed: () =>
                                                  player.toggleFavorite(track),
                                              size: 19,
                                            ),
                                            PopupMenuButton<String>(
                                              tooltip: 'More',
                                              icon: Icon(
                                                Icons.more_vert_rounded,
                                                color: p.textTertiary,
                                                size: 19,
                                              ),
                                              padding: EdgeInsets.zero,
                                              constraints: const BoxConstraints(
                                                minWidth: 32,
                                                minHeight: 32,
                                              ),
                                              color: p.surface,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              onSelected: (value) {
                                                if (value == 'next') {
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
                                                } else if (value ==
                                                    'playlist') {
                                                  _showAddToPlaylistDialog(
                                                    context,
                                                    track,
                                                  );
                                                }
                                              },
                                              itemBuilder: (_) => [
                                                PopupMenuItem(
                                                  value: 'next',
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .playlist_play_rounded,
                                                        size: 19,
                                                        color: p.textPrimary,
                                                      ),
                                                      const SizedBox(width: 10),
                                                      const Text('Play next'),
                                                    ],
                                                  ),
                                                ),
                                                PopupMenuItem(
                                                  value: 'playlist',
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        Icons
                                                            .playlist_add_rounded,
                                                        size: 19,
                                                        color: p.textPrimary,
                                                      ),
                                                      const SizedBox(width: 10),
                                                      const Text(
                                                        'Add to playlist',
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  void _showAddToPlaylistDialog(BuildContext context, Track track) {
    final p = context.oasis;
    final playerProvider = context.read<PlayerProvider>();
    final available = playerProvider.playlists;
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Add to Playlist'),
        content: SizedBox(
          width: 320,
          child: available.isEmpty
              ? const Text('No playlists created yet.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: available.length,
                  itemBuilder: (_, i) {
                    final pl = available[i];
                    return ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      leading: Icon(
                        pl.name == 'Favorites'
                            ? Icons.favorite_rounded
                            : Icons.queue_music_rounded,
                        color: pl.name == 'Favorites'
                            ? OasisPalette.favorite
                            : p.textSecondary,
                      ),
                      title: Text(
                        pl.name,
                        style: TextStyle(color: p.textPrimary),
                      ),
                      onTap: () {
                        playerProvider.addTrackToPlaylist(track, pl);
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Added to ${pl.name}')),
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

class _SheetPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _SheetPill({
    required this.label,
    required this.icon,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Material(
      color: active ? p.accent.withValues(alpha: 0.14) : p.surfaceSoft,
      borderRadius: BorderRadius.circular(OasisRadii.pill),
      child: InkWell(
        borderRadius: BorderRadius.circular(OasisRadii.pill),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(OasisRadii.pill),
            border: Border.all(color: active ? p.accent : p.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: active ? p.accent : p.textSecondary,
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: active ? p.accent : p.textPrimary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
