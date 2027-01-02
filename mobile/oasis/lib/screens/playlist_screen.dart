import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oasis/models/playlist.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/screens/player_screen.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/services/audio_picker.dart';
import 'package:oasis/services/media_io.dart';
import 'package:oasis/services/playlist_io.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/playlist_card.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:palette_generator/palette_generator.dart';
import 'package:provider/provider.dart';

class PlaylistScreen extends StatefulWidget {
  final Playlist playlist;
  final bool embedded;
  final VoidCallback? onBack;

  /// Hook registered by AppShell so desktop clicks open inside the central pane
  /// instead of pushing full-screen.
  static void Function(Playlist playlist)? onDesktopOpen;

  static void open(BuildContext context, Playlist playlist) {
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;
    if (isDesktop && onDesktopOpen != null) {
      onDesktopOpen!(playlist);
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlaylistScreen(playlist: playlist)),
    );
  }

  const PlaylistScreen({
    super.key,
    required this.playlist,
    this.embedded = false,
    this.onBack,
  });

  @override
  State<PlaylistScreen> createState() => _PlaylistScreenState();
}

enum _PlaylistSort { custom, title, artist, duration }

class _PlaylistScreenState extends State<PlaylistScreen> {
  Color? _dominantColor;
  String? _lastCoverSampled;
  bool _uploading = false;
  String _filter = '';
  _PlaylistSort _sort = _PlaylistSort.custom;
  final TextEditingController _filterCtrl = TextEditingController();

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  void _sampleLeadCover(String url) {
    final resolved = ApiService.resolveCoverUrl(url, width: 160);
    if (resolved.isEmpty || resolved == _lastCoverSampled) return;
    _lastCoverSampled = resolved;
    PaletteGenerator.fromImageProvider(
      NetworkImage(resolved),
      maximumColorCount: 12,
    ).then((palette) {
      if (!mounted) return;
      final color = palette.dominantColor?.color;
      if (color != null) {
        setState(() => _dominantColor = color);
      }
    }).catchError((_) {});
  }

  String _formatTotalDuration(List<Track> tracks) {
    final totalSec = tracks.fold<int>(0, (acc, t) => acc + t.duration);
    if (totalSec <= 0) return '';
    final hrs = totalSec ~/ 3600;
    final mins = (totalSec % 3600) ~/ 60;
    if (hrs > 0) return '${hrs}h ${mins}m';
    return '$mins min';
  }

  Future<void> _uploadIntoPlaylist(PlayerProvider player) async {
    if (!supportsAudioFilePicker) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('File upload is currently supported in the Web app'),
        ),
      );
      return;
    }
    final files = await pickAudioFiles();
    if (files.isEmpty || !mounted) return;

    setState(() => _uploading = true);
    var ok = 0;
    String? lastErr;
    for (final f in files) {
      try {
        await player.uploadLocalTrack(
          bytes: f.bytes,
          filename: f.name,
          addToPlaylist: widget.playlist,
        );
        ok++;
      } catch (e) {
        lastErr = e.toString().replaceFirst('Exception: ', '');
      }
    }
    if (!mounted) return;
    setState(() => _uploading = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok > 0
              ? 'Uploaded $ok ${ok == 1 ? 'track' : 'tracks'} to "${widget.playlist.name}"'
              : (lastErr ?? 'Upload failed'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Consumer<PlayerProvider>(
      builder: (context, player, _) {
        final isSmart = widget.playlist.id == 'smart_most_played';
        final allTracks = isSmart
            ? player.mostPlayedTracks
            : player.getTracksForPlaylist(widget.playlist);
        final q = _filter.trim().toLowerCase();
        var tracks = q.isEmpty
            ? List<Track>.from(allTracks)
            : allTracks
                .where(
                  (t) =>
                      t.title.toLowerCase().contains(q) ||
                      t.artist.toLowerCase().contains(q),
                )
                .toList();
        switch (_sort) {
          case _PlaylistSort.title:
            tracks.sort(
              (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
            );
          case _PlaylistSort.artist:
            tracks.sort(
              (a, b) =>
                  a.artist.toLowerCase().compareTo(b.artist.toLowerCase()),
            );
          case _PlaylistSort.duration:
            tracks.sort((a, b) => b.duration.compareTo(a.duration));
          case _PlaylistSort.custom:
            break;
        }
        final isFav = widget.playlist.name == 'Favorites';
        final accent = isFav ? OasisPalette.favorite : p.accent;
        final covers = allTracks.map((t) => t.albumCover).toList();
        final leadCover = covers.firstWhere(
          (c) => c.isNotEmpty,
          orElse: () => widget.playlist.coverImage,
        );
        if (!isFav && leadCover.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _sampleLeadCover(leadCover);
          });
        }
        final heroTint = isFav
            ? OasisPalette.favorite
            : (_dominantColor != null
                ? Color.lerp(p.accent, _dominantColor!, 0.30)!
                : p.accent);
        final totalDuration = _formatTotalDuration(tracks);
        final isWide = MediaQuery.sizeOf(context).width >= 720;

        return Scaffold(
          backgroundColor: p.background,
          body: Stack(
            children: [
              // Seamless ambient hero wash dissolving cleanly to transparent
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 540,
                child: IgnorePointer(
                  child: AnimatedContainer(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 420),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          heroTint.withValues(alpha: p.isDark ? 0.22 : 0.14),
                          heroTint.withValues(alpha: p.isDark ? 0.11 : 0.07),
                          heroTint.withValues(alpha: p.isDark ? 0.03 : 0.02),
                          heroTint.withValues(alpha: 0.0),
                        ],
                        stops: const [0.0, 0.36, 0.72, 1.0],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    // Top bar
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        8,
                        isWide ? 14 : 10,
                        8,
                        4,
                      ),
                      child: Row(
                        children: [
                          IconButton(
                            tooltip: 'Back',
                            icon: Icon(
                              Icons.arrow_back_rounded,
                              color: p.textPrimary,
                            ),
                            onPressed: () {
                              if (widget.embedded) {
                                widget.onBack?.call();
                              } else {
                                Navigator.pop(context);
                              }
                            },
                          ),
                          const Spacer(),
                          if (tracks.isNotEmpty)
                            IconButton(
                              tooltip: 'Add playlist to queue',
                              icon: Icon(
                                Icons.queue_music_rounded,
                                color: p.textPrimary,
                                size: 21,
                              ),
                              onPressed: () {
                                final added = player.addTracksToQueue(tracks);
                                ScaffoldMessenger.of(context)
                                  ..clearSnackBars()
                                  ..showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        added > 0
                                            ? 'Added $added ${added == 1 ? 'track' : 'tracks'} to queue'
                                            : 'All tracks are already in the queue',
                                      ),
                                    ),
                                  );
                              },
                            ),
                          if (tracks.isNotEmpty)
                            IconButton(
                              tooltip: 'Export playlist (JSON)',
                              icon: Icon(
                                Icons.file_download_outlined,
                                color: p.textPrimary,
                                size: 21,
                              ),
                              onPressed: () async {
                                final json = player.exportPlaylistJson(
                                  widget.playlist,
                                );
                                if (supportsFileDownload) {
                                  final slug = widget.playlist.name
                                      .toLowerCase()
                                      .replaceAll(
                                        RegExp(r'[^a-z0-9_-]+'),
                                        '_',
                                      );
                                  await downloadTextFile(
                                    'oasis_${slug.isEmpty ? 'playlist' : slug}.json',
                                    json,
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text('Exported playlist JSON'),
                                    ),
                                  );
                                } else {
                                  await Clipboard.setData(
                                    ClipboardData(text: json),
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Playlist JSON copied to clipboard',
                                      ),
                                    ),
                                  );
                                }
                              },
                            ),
                          if (!isSmart)
                            IconButton(
                              tooltip: 'Duplicate playlist',
                            icon: Icon(
                              Icons.copy_all_rounded,
                              color: p.textPrimary,
                              size: 20,
                            ),
                            onPressed: () async {
                              final copy = await player
                                  .duplicatePlaylist(widget.playlist);
                              if (!context.mounted || copy == null) return;
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(
                                  SnackBar(
                                    content: Text('Created "${copy.name}"'),
                                    action: SnackBarAction(
                                      label: 'Open',
                                      onPressed: () =>
                                          PlaylistScreen.open(context, copy),
                                    ),
                                  ),
                                );
                            },
                          ),
                          if (_uploading)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                            )
                          else if (supportsAudioFilePicker)
                            IconButton(
                              tooltip: 'Upload track into playlist',
                              icon: Icon(
                                Icons.upload_file_rounded,
                                color: p.textPrimary,
                              ),
                              onPressed: () => _uploadIntoPlaylist(player),
                            ),
                          if (!isFav && !isSmart) ...[
                            IconButton(
                              tooltip: 'Change cover',
                              icon: Icon(
                                Icons.image_outlined,
                                color: p.textPrimary,
                                size: 20,
                              ),
                              onPressed: () =>
                                  _showCoverDialog(context, player),
                            ),
                            IconButton(
                              tooltip: 'Rename playlist',
                              icon: Icon(
                                Icons.edit_outlined,
                                color: p.textPrimary,
                                size: 20,
                              ),
                              onPressed: () =>
                                  _showRenameDialog(context, player),
                            ),
                            IconButton(
                              tooltip: 'Delete playlist',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: p.textPrimary,
                              ),
                              onPressed: () =>
                                  _showDeleteDialog(context, player),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Expanded(
                      child: CustomScrollView(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                isWide ? 36 : 24,
                                8,
                                isWide ? 36 : 24,
                                24,
                              ),
                              child: isWide
                                  ? Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.end,
                                      children: [
                                        PlaylistCollageArtwork(
                                          playlist: widget.playlist,
                                          coverUrls: covers,
                                          size: 196,
                                          radius: OasisRadii.xl,
                                          accent: accent,
                                          isFavorites: isFav,
                                        ),
                                        const SizedBox(width: 28),
                                        Expanded(
                                          child: _buildHeroMeta(
                                            context,
                                            p,
                                            player,
                                            tracks,
                                            isFav,
                                            accent,
                                            totalDuration,
                                            centered: false,
                                          ),
                                        ),
                                      ],
                                    )
                                  : Column(
                                      children: [
                                        PlaylistCollageArtwork(
                                          playlist: widget.playlist,
                                          coverUrls: covers,
                                          size: 192,
                                          radius: OasisRadii.xl,
                                          accent: accent,
                                          isFavorites: isFav,
                                        ),
                                        const SizedBox(height: 22),
                                        _buildHeroMeta(
                                          context,
                                          p,
                                          player,
                                          tracks,
                                          isFav,
                                          accent,
                                          totalDuration,
                                          centered: true,
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                          if (allTracks.length >= 2)
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.fromLTRB(
                                  isWide ? 24 : 14,
                                  0,
                                  isWide ? 24 : 14,
                                  12,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _filterCtrl,
                                        onChanged: (v) =>
                                            setState(() => _filter = v),
                                        style: TextStyle(
                                          color: p.textPrimary,
                                          fontSize: 13.5,
                                        ),
                                        decoration: InputDecoration(
                                          hintText:
                                              'Filter tracks in playlist...',
                                          hintStyle:
                                              TextStyle(color: p.textTertiary),
                                          prefixIcon: Icon(
                                            Icons.search_rounded,
                                            size: 18,
                                            color: p.textTertiary,
                                          ),
                                          suffixIcon: _filter.isNotEmpty
                                              ? IconButton(
                                                  icon: Icon(
                                                    Icons.close_rounded,
                                                    size: 16,
                                                    color: p.textTertiary,
                                                  ),
                                                  onPressed: () {
                                                    _filterCtrl.clear();
                                                    setState(
                                                      () => _filter = '',
                                                    );
                                                  },
                                                )
                                              : null,
                                          isDense: true,
                                          filled: true,
                                          fillColor: p.surface.withValues(
                                            alpha: p.isDark ? 0.45 : 0.72,
                                          ),
                                          border: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide:
                                                BorderSide(color: p.border),
                                          ),
                                          enabledBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide:
                                                BorderSide(color: p.border),
                                          ),
                                          focusedBorder: OutlineInputBorder(
                                            borderRadius:
                                                BorderRadius.circular(12),
                                            borderSide: BorderSide(
                                              color: accent,
                                              width: 1.2,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    PopupMenuButton<_PlaylistSort>(
                                      tooltip: 'Sort tracks',
                                      initialValue: _sort,
                                      onSelected: (v) =>
                                          setState(() => _sort = v),
                                      color: p.surface,
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(
                                          value: _PlaylistSort.custom,
                                          child: Text('Custom order'),
                                        ),
                                        PopupMenuItem(
                                          value: _PlaylistSort.title,
                                          child: Text('Title A–Z'),
                                        ),
                                        PopupMenuItem(
                                          value: _PlaylistSort.artist,
                                          child: Text('Artist A–Z'),
                                        ),
                                        PopupMenuItem(
                                          value: _PlaylistSort.duration,
                                          child: Text('Duration'),
                                        ),
                                      ],
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: p.surface.withValues(
                                            alpha: p.isDark ? 0.45 : 0.72,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(color: p.border),
                                        ),
                                        child: Icon(
                                          Icons.sort_rounded,
                                          size: 18,
                                          color: _sort == _PlaylistSort.custom
                                              ? p.textSecondary
                                              : accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          if (tracks.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: _buildEmptyState(context, p, player),
                            )
                          else
                            SliverPadding(
                              padding: EdgeInsets.symmetric(
                                horizontal: isWide ? 24 : 12,
                              ),
                              sliver: SliverReorderableList(
                                itemCount: tracks.length,
                                onReorder: (oldIdx, newIdx) =>
                                    player.reorderPlaylistTracks(
                                  widget.playlist,
                                  oldIdx,
                                  newIdx,
                                ),
                                itemBuilder: (context, index) {
                                  final track = tracks[index];
                                  final isCurrent =
                                      player.currentTrack?.id == track.id;
                                  return Material(
                                    key: ValueKey(
                                      '${widget.playlist.id}_${track.id}_$index',
                                    ),
                                    color: Colors.transparent,
                                    child: AnimatedRemovableItem(
                                      onRemove: () async {
                                        final messenger =
                                            ScaffoldMessenger.of(context);
                                        if (isSmart) {
                                          final prevCount = await player
                                              .removeFromMostPlayed(track);
                                          messenger
                                            ..clearSnackBars()
                                            ..showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Removed "${track.title}" from Most Played',
                                                ),
                                                action: SnackBarAction(
                                                  label: 'Undo',
                                                  onPressed: () =>
                                                      player.restorePlayCount(
                                                    track,
                                                    prevCount,
                                                  ),
                                                ),
                                              ),
                                            );
                                          return;
                                        }
                                        final origIndex = allTracks.indexWhere(
                                          (t) => t.id == track.id,
                                        );
                                        player.removeTrackFromPlaylist(
                                          track,
                                          widget.playlist,
                                        );
                                        messenger
                                          ..clearSnackBars()
                                          ..showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Removed "${track.title}"',
                                              ),
                                              action: SnackBarAction(
                                                label: 'Undo',
                                                onPressed: () => player
                                                    .insertTrackInPlaylist(
                                                  track,
                                                  widget.playlist,
                                                  origIndex >= 0
                                                      ? origIndex
                                                      : index,
                                                ),
                                              ),
                                            ),
                                          );
                                      },
                                      builder: (context, triggerRemove) =>
                                          TrackTile(
                                        track: track,
                                        isCurrent: isCurrent,
                                        isPlaying:
                                            isCurrent && player.isPlaying,
                                        onTap: () => player.play(
                                          track,
                                          playlist: tracks,
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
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
                                                } else if (value == 'remove') {
                                                  triggerRemove();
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
                                                  value: 'remove',
                                                  child: Row(
                                                    children: [
                                                      const Icon(
                                                        Icons
                                                            .remove_circle_outline_rounded,
                                                        size: 18,
                                                        color:
                                                            OasisPalette.danger,
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Text(
                                                        'Remove',
                                                        style: TextStyle(
                                                          color: OasisPalette
                                                              .danger,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            ReorderableDragStartListener(
                                              index: index,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                  2,
                                                  6,
                                                  4,
                                                  6,
                                                ),
                                                child: Icon(
                                                  Icons.drag_handle_rounded,
                                                  color: p.textTertiary,
                                                  size: 18,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                          const SliverToBoxAdapter(
                            child: SizedBox(height: 120),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              // Floating mini-player dock inside mobile/standalone playlist view
              if (!widget.embedded && player.currentTrack != null)
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 14,
                  child: SafeArea(
                    top: false,
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 640),
                        child: const PlayerScreen(),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHeroMeta(
    BuildContext context,
    OasisPalette p,
    PlayerProvider player,
    List<Track> tracks,
    bool isFav,
    Color accent,
    String totalDuration, {
    required bool centered,
  }) {
    final count = tracks.length;
    final meta = [
      '$count ${count == 1 ? 'track' : 'tracks'}',
      if (totalDuration.isNotEmpty) totalDuration,
    ].join(' · ');

    return Column(
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(OasisRadii.pill),
          ),
          child: Text(
            isFav ? 'COLLECTION' : 'PLAYLIST',
            style: OasisText.eyebrow.copyWith(color: accent, fontSize: 10),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          widget.playlist.name,
          textAlign: centered ? TextAlign.center : TextAlign.left,
          style: OasisText.pageTitle.copyWith(
            color: p.textPrimary,
            fontSize: centered ? 26 : 36,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          meta,
          style: OasisText.subtitle.copyWith(color: p.textSecondary),
        ),
        const SizedBox(height: 18),
        Wrap(
          alignment: centered ? WrapAlignment.center : WrapAlignment.start,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            if (tracks.isNotEmpty)
              Builder(
                builder: (_) {
                  final curId = player.currentTrack?.id;
                  final isActiveHere =
                      curId != null && tracks.any((t) => t.id == curId);
                  final isPlayingHere = isActiveHere && player.isPlaying;
                  final label = isPlayingHere
                      ? 'Pause'
                      : (isActiveHere ? 'Resume' : 'Play');
                  final icon = isPlayingHere
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded;

                  return SizedBox(
                    width: 128,
                    height: 44,
                    child: FilledButton.icon(
                      onPressed: () {
                        if (isPlayingHere) {
                          player.pause();
                        } else if (isActiveHere) {
                          player.resume();
                        } else {
                          player.play(tracks.first, playlist: tracks);
                        }
                      },
                      icon: AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 180),
                        child: Icon(
                          icon,
                          key: ValueKey(isPlayingHere),
                          size: 21,
                        ),
                      ),
                      label: Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: isFav ? Colors.white : p.onAccent,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(OasisRadii.pill),
                        ),
                      ),
                    ),
                  );
                },
              ),
            if (tracks.isNotEmpty)
              SizedBox(
                height: 44,
                child: OutlinedButton.icon(
                  onPressed: () {
                    if (!player.isShuffle) player.toggleShuffle();
                    final start =
                        tracks[math.Random().nextInt(tracks.length)];
                    player.play(start, playlist: tracks);
                  },
                  icon: const Icon(Icons.shuffle_rounded, size: 18),
                  label: const Text(
                    'Shuffle',
                    maxLines: 1,
                    softWrap: false,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.textPrimary,
                    backgroundColor: p.surface,
                    side: BorderSide(color: p.border),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OasisRadii.pill),
                    ),
                  ),
                ),
              ),
            if (supportsAudioFilePicker)
              Tooltip(
                message: _uploading ? 'Uploading...' : 'Add audio file',
                child: SizedBox(
                  width: 44,
                  height: 44,
                  child: OutlinedButton(
                    onPressed:
                        _uploading ? null : () => _uploadIntoPlaylist(player),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.textPrimary,
                      backgroundColor: p.surface,
                      side: BorderSide(color: p.border),
                      padding: EdgeInsets.zero,
                      shape: const CircleBorder(),
                    ),
                    child: _uploading
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.upload_file_rounded, size: 19),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    OasisPalette p,
    PlayerProvider player,
  ) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.music_off_rounded, size: 52, color: p.textTertiary),
            const SizedBox(height: 14),
            Text(
              'No tracks yet',
              style: OasisText.body.copyWith(
                color: p.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Add tracks from Search or upload your own audio files directly.',
              textAlign: TextAlign.center,
              style: OasisText.subtitle.copyWith(color: p.textSecondary),
            ),
          ],
        ),
      ),
    );
  }

  void _showCoverDialog(BuildContext context, PlayerProvider player) {
    final p = context.oasis;
    final current = widget.playlist.coverImage;
    final ctrl = TextEditingController(
      text: current.startsWith('data:') ? '' : current,
    );
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        ctx,
        title: const Text('Playlist cover'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (supportsLocalImagePicker) ...[
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: p.onAccent,
                ),
                onPressed: () async {
                  final dataUri = await pickCoverImageAsDataUri();
                  if (dataUri == null || !ctx.mounted) return;
                  await player.setPlaylistCover(widget.playlist, dataUri);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: const Text('Choose image'),
              ),
              const SizedBox(height: 12),
            ],
            TextField(
              controller: ctrl,
              decoration: const InputDecoration(
                labelText: 'Or paste image URL',
                hintText: 'https://...',
              ),
            ),
            if (current.isNotEmpty) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: () async {
                  await player.setPlaylistCover(widget.playlist, '');
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                icon: Icon(
                  Icons.refresh_rounded,
                  size: 17,
                  color: p.textSecondary,
                ),
                label: Text(
                  'Reset to auto collage',
                  style: TextStyle(color: p.textSecondary),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final url = ctrl.text.trim();
              if (url.isNotEmpty) {
                await player.setPlaylistCover(widget.playlist, url);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showRenameDialog(BuildContext context, PlayerProvider player) {
    final p = context.oasis;
    final ctrl = TextEditingController(text: widget.playlist.name);
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Rename playlist'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: TextStyle(color: p.textPrimary),
          decoration: InputDecoration(
            hintText: 'New name',
            hintStyle: TextStyle(color: p.textTertiary),
            filled: true,
            fillColor: p.surfaceSoft,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final next = ctrl.text.trim();
              if (next.isNotEmpty) {
                player.renamePlaylist(widget.playlist, next);
                setState(() {});
                Navigator.pop(ctx);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).whenComplete(ctrl.dispose);
  }

  void _showDeleteDialog(BuildContext context, PlayerProvider player) {
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Delete playlist?'),
        content: const Text('This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: OasisPalette.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              player.deletePlaylist(widget.playlist);
              Navigator.pop(ctx);
              if (widget.embedded) {
                widget.onBack?.call();
              } else {
                Navigator.pop(context);
              }
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
