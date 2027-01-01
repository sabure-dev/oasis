import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:oasis/models/saved_collection.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/album_sheet.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:provider/provider.dart';

/// Translucent Apple Music-style artist sheet split cleanly into:
/// - **Releases**: live discography fetched from Internet Archive
/// - **Saved**: every album & track by this artist actually saved in the user's library
class ArtistSheet extends StatefulWidget {
  final String artistName;
  final String coverUrl;
  final List<Track> fallbackTracks;
  final ValueChanged<String>? onExploreArtist;

  /// Optional global hook registered by AppShell to jump to full Explore search.
  static ValueChanged<String>? onExplore;

  const ArtistSheet({
    super.key,
    required this.artistName,
    this.coverUrl = '',
    this.fallbackTracks = const [],
    this.onExploreArtist,
  });

  static Future<void> show(
    BuildContext context, {
    required String artistName,
    String coverUrl = '',
    List<Track> fallbackTracks = const [],
    ValueChanged<String>? onExploreArtist,
  }) {
    final clean = artistName.trim();
    if (clean.isEmpty) return Future.value();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ArtistSheet(
        artistName: clean,
        coverUrl: coverUrl,
        fallbackTracks: fallbackTracks,
        onExploreArtist: onExploreArtist ?? onExplore,
      ),
    );
  }

  @override
  State<ArtistSheet> createState() => _ArtistSheetState();
}

class _ArtistSheetState extends State<ArtistSheet> {
  late Future<List<Track>> _releasesFuture;
  bool _loadingTopRelease = false;
  int _tabIndex = 0; // 0 = Releases (Internet Archive), 1 = Saved (Library)

  @override
  void initState() {
    super.initState();
    _releasesFuture = _fetchReleases();
  }

  Future<List<Track>> _fetchReleases() async {
    final query = widget.artistName.trim();
    final raw = await ApiService.instance.search(
      query,
      limit: 30,
      musicOnly: true,
      sort: 'downloads desc',
    );
    final seen = <String>{};
    final needle = query.toLowerCase();
    final unique = <Track>[];
    for (final item in raw) {
      final id = (item.identifier != null && item.identifier!.isNotEmpty)
          ? item.identifier!
          : item.id;
      if (id.isEmpty || !seen.add(id)) continue;
      unique.add(item);
    }
    unique.sort((a, b) {
      final aExact = a.artist.trim().toLowerCase() == needle;
      final bExact = b.artist.trim().toLowerCase() == needle;
      if (aExact != bExact) return aExact ? -1 : 1;
      final aMatch = a.artist.toLowerCase().contains(needle);
      final bMatch = b.artist.toLowerCase().contains(needle);
      if (aMatch != bMatch) return aMatch ? -1 : 1;
      return b.downloads.compareTo(a.downloads);
    });
    return unique;
  }

  Future<void> _playFromTopRelease(
    PlayerProvider player,
    List<Track> releases, {
    bool shuffle = false,
  }) async {
    if (releases.isEmpty || _loadingTopRelease) return;
    setState(() => _loadingTopRelease = true);
    try {
      final top = releases.first;
      final id = (top.identifier != null && top.identifier!.isNotEmpty)
          ? top.identifier!
          : top.id;
      final tracks = await ApiService.instance.getItemTracks(id);
      if (!mounted) return;
      if (tracks.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No playable audio found in "${top.title}"')),
        );
        return;
      }
      final queue = List<Track>.from(tracks);
      if (shuffle) queue.shuffle(math.Random());
      await player.play(queue.first, playlist: queue);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Offline: could not load release tracks right now'),
        ),
      );
    } finally {
      if (mounted) setState(() => _loadingTopRelease = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return DraggableScrollableSheet(
      initialChildSize: 0.80,
      minChildSize: 0.48,
      maxChildSize: 0.94,
      builder: (_, scrollController) {
        return AppleGlassSheet(
          tintColor: p.accent,
          child: Consumer<PlayerProvider>(
            builder: (context, player, _) {
              final savedAlbums =
                  player.getSavedAlbumsForArtist(widget.artistName);
              final savedTracks = player.getSavedTracksForArtist(
                widget.artistName,
                extra: widget.fallbackTracks,
              );
              final savedTotal = savedAlbums.length + savedTracks.length;

              return FutureBuilder<List<Track>>(
                future: _releasesFuture,
                builder: (context, snapshot) {
                  final releases = snapshot.data ?? const <Track>[];
                  final isLoading =
                      snapshot.connectionState == ConnectionState.waiting;
                  final hasError = snapshot.hasError;
                  final resolvedCover = widget.coverUrl.isNotEmpty
                      ? widget.coverUrl
                      : (releases.isNotEmpty
                          ? releases.first.albumCover
                          : (savedTracks.isNotEmpty
                              ? savedTracks.first.albumCover
                              : ''));

                  final canPlayActive = _tabIndex == 0
                      ? releases.isNotEmpty
                      : savedTracks.isNotEmpty;

                  final subtitleParts = <String>[
                    if (isLoading)
                      'Loading releases...'
                    else if (releases.isNotEmpty)
                      '${releases.length} ${releases.length == 1 ? 'release' : 'releases'}'
                    else if (hasError)
                      'Offline',
                    if (savedTracks.isNotEmpty)
                      '${savedTracks.length} saved ${savedTracks.length == 1 ? 'track' : 'tracks'}',
                  ];

                  final savedLabel =
                      savedTotal > 0 ? 'Saved ($savedTotal)' : 'Saved';
                  final releasesLabel = releases.isNotEmpty
                      ? 'Releases (${releases.length})'
                      : 'Releases';

                  return Column(
                    children: [
                      // Hero Header
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: p.shadow,
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: OasisArtwork(
                                url: resolvedCover,
                                size: 84,
                                radius: 42,
                                fallbackIcon: Icons.person_rounded,
                                fallbackColor: p.accent,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.artistName,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 21,
                                      letterSpacing: -0.4,
                                      height: 1.15,
                                    ),
                                  ),
                                  if (subtitleParts.isNotEmpty) ...[
                                    const SizedBox(height: 5),
                                    Text(
                                      subtitleParts.join(' · '),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OasisText.subtitle
                                          .copyWith(color: p.textSecondary),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      Builder(
                                        builder: (_) {
                                          final saved = player.isArtistSaved(
                                            widget.artistName,
                                          );
                                          return _ArtistPill(
                                            label:
                                                saved ? 'Saved' : 'Save artist',
                                            icon: saved
                                                ? Icons.person_rounded
                                                : Icons.person_add_alt_rounded,
                                            active: saved,
                                            onTap: () =>
                                                player.toggleSaveArtist(
                                              name: widget.artistName,
                                              coverUrl: resolvedCover,
                                              tracks: savedTracks,
                                            ),
                                          );
                                        },
                                      ),
                                      if (widget.onExploreArtist != null)
                                        _ArtistPill(
                                          label: 'Explore',
                                          icon: Icons.search_rounded,
                                          active: false,
                                          onTap: () {
                                            final cb = widget.onExploreArtist!;
                                            Navigator.pop(context);
                                            cb(widget.artistName);
                                          },
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (canPlayActive)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                          child: Row(
                            children: [
                              Expanded(
                                child: FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: p.accent,
                                    foregroundColor: p.onAccent,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 11,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        OasisRadii.md,
                                      ),
                                    ),
                                  ),
                                  onPressed: _loadingTopRelease
                                      ? null
                                      : () {
                                          if (_tabIndex == 1 &&
                                              savedTracks.isNotEmpty) {
                                            player.play(
                                              savedTracks.first,
                                              playlist: savedTracks,
                                            );
                                          } else if (releases.isNotEmpty) {
                                            _playFromTopRelease(
                                              player,
                                              releases,
                                            );
                                          }
                                        },
                                  icon: _loadingTopRelease
                                      ? SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: p.onAccent,
                                          ),
                                        )
                                      : const Icon(
                                          Icons.play_arrow_rounded,
                                          size: 20,
                                        ),
                                  label: Text(
                                    _loadingTopRelease ? 'Loading...' : 'Play',
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: p.textPrimary,
                                    side: BorderSide(color: p.border),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 11,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(
                                        OasisRadii.md,
                                      ),
                                    ),
                                  ),
                                  onPressed: _loadingTopRelease
                                      ? null
                                      : () {
                                          if (_tabIndex == 1 &&
                                              savedTracks.isNotEmpty) {
                                            final copy = List<Track>.from(
                                              savedTracks,
                                            )..shuffle(math.Random());
                                            player.play(
                                              copy.first,
                                              playlist: copy,
                                            );
                                          } else if (releases.isNotEmpty) {
                                            _playFromTopRelease(
                                              player,
                                              releases,
                                              shuffle: true,
                                            );
                                          }
                                        },
                                  icon: const Icon(
                                    Icons.shuffle_rounded,
                                    size: 18,
                                  ),
                                  label: const Text('Shuffle'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      // Clean split between online releases and library saved items
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: SlidingSegmentBar(
                            labels: [releasesLabel, savedLabel],
                            selectedIndex: _tabIndex,
                            onChanged: (idx) => setState(() => _tabIndex = idx),
                          ),
                        ),
                      ),
                      Divider(color: p.border, height: 1),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          child: _tabIndex == 0
                              ? _buildReleasesTab(
                                  context,
                                  scrollController: scrollController,
                                  isLoading: isLoading,
                                  hasError: hasError,
                                  releases: releases,
                                  savedCount: savedTotal,
                                )
                              : _buildSavedTab(
                                  context,
                                  player: player,
                                  scrollController: scrollController,
                                  savedAlbums: savedAlbums,
                                  savedTracks: savedTracks,
                                ),
                        ),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildReleasesTab(
    BuildContext context, {
    required ScrollController scrollController,
    required bool isLoading,
    required bool hasError,
    required List<Track> releases,
    required int savedCount,
  }) {
    final p = context.oasis;
    if (isLoading) {
      return const Center(
        key: ValueKey('artist_releases_loading'),
        child: CircularProgressIndicator(),
      );
    }

    if (releases.isEmpty) {
      return Center(
        key: const ValueKey('artist_releases_empty'),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasError
                    ? Icons.wifi_off_rounded
                    : Icons.library_music_outlined,
                size: 36,
                color: p.textTertiary,
              ),
              const SizedBox(height: 12),
              Text(
                hasError
                    ? 'Cannot reach Internet Archive'
                    : 'No releases found for ${widget.artistName}',
                textAlign: TextAlign.center,
                style: OasisText.body.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (hasError)
                    OutlinedButton.icon(
                      onPressed: () => setState(() {
                        _releasesFuture = _fetchReleases();
                      }),
                      icon: const Icon(Icons.refresh_rounded, size: 17),
                      label: const Text('Retry'),
                    ),
                  if (savedCount > 0)
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: p.accent,
                        foregroundColor: p.onAccent,
                      ),
                      onPressed: () => setState(() => _tabIndex = 1),
                      icon: const Icon(Icons.bookmark_rounded, size: 17),
                      label: Text('Open Saved ($savedCount)'),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      key: const ValueKey('artist_releases_list'),
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
      itemCount: releases.length,
      itemBuilder: (context, index) {
        final item = releases[index];
        final identifier =
            (item.identifier != null && item.identifier!.isNotEmpty)
                ? item.identifier!
                : item.id;
        final meta = [
          if (item.artist.isNotEmpty) item.artist,
          if (item.releaseDate.isNotEmpty) item.releaseDate,
          if (item.downloads > 0) '↓ ${item.downloads}',
        ].join(' · ');
        return Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(OasisRadii.md),
              hoverColor: p.accent.withValues(alpha: 0.08),
              onTap: () {
                AlbumTracklistSheet.show(
                  context,
                  title: item.title,
                  artist: item.artist,
                  coverUrl: item.albumCover,
                  identifier: identifier,
                  releaseDate: item.releaseDate,
                );
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    OasisArtwork(
                      url: item.albumCover,
                      size: 48,
                      radius: 10,
                      fallbackIcon: Icons.album_rounded,
                      fallbackColor: p.accent,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OasisText.body.copyWith(
                              color: p.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (meta.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: OasisText.caption
                                  .copyWith(color: p.textTertiary),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: p.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSavedTab(
    BuildContext context, {
    required PlayerProvider player,
    required ScrollController scrollController,
    required List<SavedCollection> savedAlbums,
    required List<Track> savedTracks,
  }) {
    final p = context.oasis;
    if (savedAlbums.isEmpty && savedTracks.isEmpty) {
      return Center(
        key: const ValueKey('artist_saved_empty'),
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.bookmark_border_rounded,
                size: 36,
                color: p.textTertiary,
              ),
              const SizedBox(height: 12),
              Text(
                'Nothing saved for ${widget.artistName} yet',
                textAlign: TextAlign.center,
                style: OasisText.body.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Like tracks, add them to playlists, or bookmark albums to see them here.',
                textAlign: TextAlign.center,
                style: OasisText.caption.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      key: const ValueKey('artist_saved_list'),
      controller: scrollController,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        if (savedAlbums.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
            child: Text(
              'SAVED ALBUMS',
              style: OasisText.eyebrow.copyWith(color: p.textTertiary),
            ),
          ),
          ...savedAlbums.map((album) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(OasisRadii.md),
                  hoverColor: p.accent.withValues(alpha: 0.08),
                  onTap: () {
                    if (album.identifier != null &&
                        album.identifier!.isNotEmpty) {
                      AlbumTracklistSheet.show(
                        context,
                        title: album.title,
                        artist: album.subtitle,
                        coverUrl: album.coverUrl,
                        identifier: album.identifier!,
                        fallbackTracks: album.sampleTracks,
                      );
                    } else if (album.sampleTracks.isNotEmpty) {
                      player.play(
                        album.sampleTracks.first,
                        playlist: album.sampleTracks,
                      );
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        OasisArtwork(
                          url: album.coverUrl,
                          size: 48,
                          radius: 10,
                          fallbackIcon: Icons.album_rounded,
                          fallbackColor: p.accent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                album.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: OasisText.body.copyWith(
                                  color: p.textPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                album.sampleTracks.isNotEmpty
                                    ? '${album.sampleTracks.length} ${album.sampleTracks.length == 1 ? 'track' : 'tracks'}'
                                    : 'Saved album',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: OasisText.caption
                                    .copyWith(color: p.textTertiary),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: p.textTertiary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ],
        if (savedTracks.isNotEmpty) ...[
          Padding(
            padding: EdgeInsets.fromLTRB(
              10,
              savedAlbums.isNotEmpty ? 14 : 0,
              10,
              8,
            ),
            child: Text(
              'SAVED TRACKS · ${savedTracks.length}',
              style: OasisText.eyebrow.copyWith(color: p.textTertiary),
            ),
          ),
          ...savedTracks.map((track) {
            final isCurrent = player.currentTrack?.id == track.id;
            return TrackTile(
              track: track,
              isCurrent: isCurrent,
              isPlaying: isCurrent && player.isPlaying,
              subtitle: [
                if (track.album.isNotEmpty && track.album != track.title)
                  track.album,
                if (track.duration > 0) track.formattedDuration,
              ].join(' · '),
              onTap: () => player.play(track, playlist: savedTracks),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedFavoriteButton(
                    isFavorite: player.isFavorite(track),
                    onPressed: () => player.toggleFavorite(track),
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
                            content: Text('Queued "${track.title}" next'),
                          ),
                        );
                    },
                  ),
                ],
              ),
            );
          }),
        ],
      ],
    );
  }
}

class _ArtistPill extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool active;
  final VoidCallback onTap;

  const _ArtistPill({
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
