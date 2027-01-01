import 'package:flutter/material.dart';
import 'package:oasis/models/playlist.dart';
import 'package:oasis/models/saved_collection.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/screens/playlist_screen.dart';
import 'package:oasis/services/audio_picker.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/album_sheet.dart';
import 'package:oasis/widgets/artist_sheet.dart';
import 'package:oasis/widgets/playlist_card.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:provider/provider.dart';

class LibraryScreen extends StatefulWidget {
  final ValueNotifier<int>? tabNotifier;

  const LibraryScreen({super.key, this.tabNotifier});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  int _tabIndex = 0;
  int _tabDirection = 1;
  bool _uploading = false;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.tabNotifier?.value ?? 0;
    widget.tabNotifier?.addListener(_onExternalTabChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PlayerProvider>().loadUploadedTracks();
    });
  }

  void _onExternalTabChange() {
    final next = widget.tabNotifier?.value;
    if (next == null || next == _tabIndex || !mounted) return;
    setState(() {
      _tabDirection = next >= _tabIndex ? 1 : -1;
      _tabIndex = next;
    });
    if (next == 3) {
      context.read<PlayerProvider>().loadUploadedTracks();
    }
  }

  @override
  void dispose() {
    widget.tabNotifier?.removeListener(_onExternalTabChange);
    super.dispose();
  }

  void _setTab(int index) {
    if (_tabIndex == index) return;
    setState(() {
      _tabDirection = index >= _tabIndex ? 1 : -1;
      _tabIndex = index;
    });
    widget.tabNotifier?.value = index;
    if (index == 3) {
      context.read<PlayerProvider>().loadUploadedTracks();
    }
  }

  Future<void> _handleUpload(PlayerProvider player) async {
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
    var uploadedCount = 0;
    String? errorMsg;

    for (final file in files) {
      try {
        await player.uploadLocalTrack(
          bytes: file.bytes,
          filename: file.name,
        );
        uploadedCount++;
      } catch (e) {
        errorMsg = e.toString().replaceFirst('Exception: ', '');
      }
    }

    if (!mounted) return;
    setState(() {
      _uploading = false;
      if (uploadedCount > 0) _tabIndex = 3;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          uploadedCount > 0
              ? 'Uploaded $uploadedCount ${uploadedCount == 1 ? 'track' : 'tracks'}'
              : (errorMsg ?? 'Upload failed'),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWide = screenWidth >= 720;
    final hPad = isWide ? 32.0 : 20.0;
    final crossAxisCount = screenWidth >= 1100
        ? 5
        : (screenWidth >= 820 ? 4 : (screenWidth >= 560 ? 3 : 2));

    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(hPad, isWide ? 44 : 40, hPad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Consumer<PlayerProvider>(
                builder: (context, player, _) {
                  final showUpload =
                      _tabIndex == 3 && supportsAudioFilePicker;
                  final showNewPlaylist = _tabIndex == 0;
                  final Widget? actionButton = showNewPlaylist
                      ? FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: p.accent,
                            foregroundColor: p.onAccent,
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 8,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(OasisRadii.pill),
                            ),
                          ),
                          onPressed: () => _showCreateDialog(context),
                          icon: const Icon(Icons.add_rounded, size: 17),
                          label: const Text(
                            'New playlist',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      : (showUpload
                          ? OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: p.textPrimary,
                                backgroundColor: p.surface,
                                side: BorderSide(color: p.border),
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(OasisRadii.pill),
                                ),
                              ),
                              onPressed: _uploading
                                  ? null
                                  : () => _handleUpload(player),
                              icon: _uploading
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.upload_file_rounded,
                                      size: 17,
                                    ),
                              label: Text(
                                _uploading ? 'Uploading...' : 'Upload',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            )
                          : null);

                  final segmentBar = SlidingSegmentBar(
                    labels: const [
                      'Playlists',
                      'Artists',
                      'Albums',
                      'Uploads',
                    ],
                    selectedIndex: _tabIndex,
                    onChanged: _setTab,
                  );

                  if (screenWidth >= 780) {
                    return Row(
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: segmentBar,
                          ),
                        ),
                        if (actionButton != null) ...[
                          const SizedBox(width: 16),
                          actionButton,
                        ],
                      ],
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      segmentBar,
                      if (actionButton != null) ...[
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerRight,
                          child: actionButton,
                        ),
                      ],
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              Expanded(
                child: Consumer<PlayerProvider>(
                  builder: (context, player, _) {
                    final Widget tabContent;
                    if (_tabIndex == 0) {
                      final hasMostPlayed =
                          player.mostPlayedTracks.isNotEmpty;
                      final listItems = [
                        if (hasMostPlayed) player.mostPlayedPlaylist,
                        ...player.playlists,
                      ];
                      tabContent = GridView.builder(
                        key: const ValueKey('lib_playlists'),
                        padding: const EdgeInsets.only(bottom: 160),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          childAspectRatio: 0.78,
                        ),
                        itemCount: listItems.length,
                        itemBuilder: (context, index) {
                          final playlist = listItems[index];
                          final isSmart =
                              playlist.id == 'smart_most_played';
                          return StaggeredReveal(
                            index: index,
                            child: PlaylistCard(
                              playlist: playlist,
                              isGrid: true,
                              onTap: () =>
                                  PlaylistScreen.open(context, playlist),
                              onLongPress: (playlist.name == 'Favorites' ||
                                      isSmart)
                                  ? null
                                  : () => _showDeleteDialog(
                                        context,
                                        player,
                                        playlist,
                                      ),
                            ),
                          );
                        },
                      );
                    } else if (_tabIndex == 1) {
                      tabContent = KeyedSubtree(
                        key: const ValueKey('lib_artists'),
                        child: _buildSavedList(
                          context,
                          player,
                          player.savedArtists,
                          emptyTitle: 'No saved artists yet',
                          emptySubtitle:
                              'Bookmark artists from Search, albums, or the player to keep them here.',
                          icon: Icons.person_rounded,
                          roundArtwork: true,
                        ),
                      );
                    } else if (_tabIndex == 2) {
                      tabContent = KeyedSubtree(
                        key: const ValueKey('lib_albums'),
                        child: _buildSavedList(
                          context,
                          player,
                          player.savedAlbums,
                          emptyTitle: 'No saved albums yet',
                          emptySubtitle:
                              'Bookmark albums from Search or the player to keep them here.',
                          icon: Icons.album_rounded,
                          roundArtwork: false,
                        ),
                      );
                    } else {
                      tabContent = KeyedSubtree(
                        key: const ValueKey('lib_uploads'),
                        child: _buildUploadsList(context, player),
                      );
                    }

                    final reducedMotion =
                        MediaQuery.disableAnimationsOf(context);
                    return ClipRect(
                      child: AnimatedSwitcher(
                        duration: reducedMotion
                            ? Duration.zero
                            : const Duration(milliseconds: 280),
                        switchInCurve: Curves.easeOutQuart,
                        switchOutCurve: Curves.easeInCubic,
                        transitionBuilder: (child, anim) {
                          if (reducedMotion) return child;
                          final isEntering = child.key == tabContent.key;
                          final dx = isEntering
                              ? 0.05 * _tabDirection
                              : -0.04 * _tabDirection;
                          return FadeTransition(
                            opacity: anim,
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: Offset(dx, 0),
                                end: Offset.zero,
                              ).animate(anim),
                              child: child,
                            ),
                          );
                        },
                        child: tabContent,
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUploadsList(BuildContext context, PlayerProvider player) {
    final p = context.oasis;
    if (player.loadingUploads && player.uploadedTracks.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    final tracks = player.uploadedTracks;
    if (tracks.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 16, 32, 148),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: p.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.border),
                ),
                child: Icon(
                  Icons.cloud_upload_outlined,
                  size: 32,
                  color: p.textTertiary,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'No uploaded tracks yet',
                textAlign: TextAlign.center,
                style: OasisText.body.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Add MP3, M4A, WAV, FLAC, or OGG files from your device. Stored 100% locally in your browser — never uploaded to a server.',
                textAlign: TextAlign.center,
                style: OasisText.subtitle.copyWith(color: p.textSecondary),
              ),
              if (supportsAudioFilePicker) ...[
                const SizedBox(height: 18),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OasisRadii.pill),
                    ),
                  ),
                  onPressed: _uploading ? null : () => _handleUpload(player),
                  icon: const Icon(Icons.upload_file_rounded, size: 18),
                  label: const Text('Choose audio files'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 160),
      itemCount: tracks.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          final curId = player.currentTrack?.id;
          final isActiveHere =
              curId != null && tracks.any((t) => t.id == curId);
          final isPlayingHere = isActiveHere && player.isPlaying;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.onAccent,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OasisRadii.pill),
                    ),
                  ),
                  onPressed: () {
                    if (isPlayingHere) {
                      player.pause();
                    } else if (isActiveHere) {
                      player.resume();
                    } else {
                      player.play(tracks.first, playlist: tracks);
                    }
                  },
                  icon: Icon(
                    isPlayingHere
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    size: 20,
                  ),
                  label: Text(
                    isPlayingHere
                        ? 'Pause'
                        : (isActiveHere ? 'Resume' : 'Play all'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: p.textPrimary,
                    backgroundColor: p.surface,
                    side: BorderSide(color: p.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(OasisRadii.pill),
                    ),
                  ),
                  onPressed: () {
                    final shuffled = List<Track>.from(tracks)..shuffle();
                    player.play(shuffled.first, playlist: shuffled);
                  },
                  icon: const Icon(Icons.shuffle_rounded, size: 18),
                  label: const Text('Shuffle'),
                ),
              ],
            ),
          );
        }
        final track = tracks[index - 1];
        final isCur = player.currentTrack?.id == track.id;
        return TrackTile(
          track: track,
          isCurrent: isCur,
          isPlaying: isCur && player.isPlaying,
          subtitle: '${track.artist} · Local',
          onTap: () => player.play(track, playlist: tracks),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Edit track info',
                icon: Icon(
                  Icons.edit_outlined,
                  color: p.textSecondary,
                  size: 19,
                ),
                onPressed: () =>
                    _showEditUploadDialog(context, player, track),
              ),
              IconButton(
                tooltip: 'Add to playlist',
                icon: Icon(
                  Icons.playlist_add_rounded,
                  color: p.textSecondary,
                  size: 20,
                ),
                onPressed: () =>
                    _showAddUploadToPlaylistDialog(context, player, track),
              ),
              IconButton(
                tooltip: 'Delete uploaded track',
                icon: Icon(
                  Icons.delete_outline_rounded,
                  color: p.textTertiary,
                  size: 19,
                ),
                onPressed: () async {
                  try {
                    await player.deleteUploadedTrack(track);
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Deleted "${track.title}"')),
                      );
                    }
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Delete failed: $e')),
                      );
                    }
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showEditUploadDialog(
    BuildContext context,
    PlayerProvider player,
    Track track,
  ) {
    final p = context.oasis;
    final titleCtrl = TextEditingController(text: track.title);
    final artistCtrl = TextEditingController(text: track.artist);
    final albumCtrl = TextEditingController(text: track.album);
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Edit track info'),
        content: SizedBox(
          width: 340,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                style: TextStyle(color: p.textPrimary),
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: artistCtrl,
                style: TextStyle(color: p.textPrimary),
                decoration: const InputDecoration(labelText: 'Artist'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: albumCtrl,
                style: TextStyle(color: p.textPrimary),
                decoration: const InputDecoration(labelText: 'Album'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await player.updateUploadedTrackMetadata(
                track: track,
                title: titleCtrl.text,
                artist: artistCtrl.text,
                album: albumCtrl.text,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Track info updated')),
                );
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).whenComplete(() {
      titleCtrl.dispose();
      artistCtrl.dispose();
      albumCtrl.dispose();
    });
  }

  void _showAddUploadToPlaylistDialog(
    BuildContext context,
    PlayerProvider player,
    Track track,
  ) {
    final p = context.oasis;
    final available = player.playlists;
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Add to Playlist'),
        content: SizedBox(
          width: 320,
          child: available.isEmpty
              ? const Text('Create a playlist first.')
              : ListView.builder(
                  shrinkWrap: true,
                  itemCount: available.length,
                  itemBuilder: (_, i) {
                    final pl = available[i];
                    return ListTile(
                      leading: Icon(
                        pl.name == 'Favorites'
                            ? Icons.favorite_rounded
                            : Icons.queue_music_rounded,
                        color: pl.name == 'Favorites'
                            ? OasisPalette.favorite
                            : p.textSecondary,
                      ),
                      title: Text(pl.name, style: TextStyle(color: p.textPrimary)),
                      onTap: () {
                        player.addTrackToPlaylist(track, pl);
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

  Widget _buildSavedList(
    BuildContext context,
    PlayerProvider player,
    List<SavedCollection> items, {
    required String emptyTitle,
    required String emptySubtitle,
    required IconData icon,
    required bool roundArtwork,
  }) {
    final p = context.oasis;
    if (items.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(32, 16, 32, 148),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: p.surface,
                  shape: BoxShape.circle,
                  border: Border.all(color: p.border),
                ),
                child: Icon(icon, size: 30, color: p.textTertiary),
              ),
              const SizedBox(height: 14),
              Text(
                emptyTitle,
                textAlign: TextAlign.center,
                style: OasisText.body.copyWith(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                emptySubtitle,
                textAlign: TextAlign.center,
                style: OasisText.subtitle.copyWith(color: p.textSecondary),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 160),
      itemCount: items.length,
      itemBuilder: (context, index) {
        final item = items[index];
        final isAlbum = item.kind == SavedCollectionKind.album;
        final subtitleParts = <String>[
          if (isAlbum && item.subtitle.isNotEmpty) item.subtitle,
          if (isAlbum && item.sampleTracks.isNotEmpty)
            '${item.sampleTracks.length} ${item.sampleTracks.length == 1 ? 'track' : 'tracks'}',
          if (!isAlbum) ...[
            if (player.getSavedAlbumsForArtist(item.title).isNotEmpty)
              '${player.getSavedAlbumsForArtist(item.title).length} saved ${player.getSavedAlbumsForArtist(item.title).length == 1 ? 'album' : 'albums'}',
            if (player
                .getSavedTracksForArtist(item.title, extra: item.sampleTracks)
                .isNotEmpty)
              '${player.getSavedTracksForArtist(item.title, extra: item.sampleTracks).length} saved ${player.getSavedTracksForArtist(item.title, extra: item.sampleTracks).length == 1 ? 'track' : 'tracks'}',
          ],
        ];
        final subtitleText = subtitleParts.isNotEmpty
            ? subtitleParts.join(' · ')
            : (isAlbum ? 'Saved album' : 'Artist');

        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(OasisRadii.md),
              hoverColor: p.accent.withValues(alpha: 0.08),
              onTap: () => _openSavedCollection(context, player, item),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(
                  children: [
                    OasisArtwork(
                      url: item.coverUrl,
                      size: 50,
                      radius: roundArtwork ? 25 : OasisRadii.sm,
                      fallbackIcon: icon,
                      fallbackColor: p.accent,
                    ),
                    const SizedBox(width: 14),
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
                          const SizedBox(height: 2),
                          Text(
                            subtitleText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OasisText.caption
                                .copyWith(color: p.textTertiary),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Remove from saved',
                      icon: Icon(
                        Icons.bookmark_rounded,
                        color: p.accent,
                        size: 20,
                      ),
                      onPressed: () {
                        player.removeSavedCollection(item.id);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Removed "${item.title}"'),
                          ),
                        );
                      },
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

  void _openSavedCollection(
    BuildContext context,
    PlayerProvider player,
    SavedCollection item,
  ) {
    if (item.kind == SavedCollectionKind.artist) {
      ArtistSheet.show(
        context,
        artistName: item.title,
        coverUrl: item.coverUrl,
        fallbackTracks: item.sampleTracks,
      );
      return;
    }
    if (item.identifier != null && item.identifier!.isNotEmpty) {
      AlbumTracklistSheet.show(
        context,
        title: item.title,
        artist: item.subtitle,
        coverUrl: item.coverUrl,
        identifier: item.identifier!,
        fallbackTracks: item.sampleTracks,
      );
      return;
    }
    if (item.sampleTracks.isNotEmpty) {
      player.play(item.sampleTracks.first, playlist: item.sampleTracks);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('No cached tracks yet for ${item.title}')),
    );
  }

  void _showCreateDialog(BuildContext context) {
    final p = context.oasis;
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('New Playlist'),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(color: p.textPrimary),
          decoration: InputDecoration(
            filled: true,
            fillColor: p.surfaceSoft,
            hintText: 'Playlist name',
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(OasisRadii.md),
              borderSide: BorderSide(color: p.border),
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
              final name = controller.text.trim();
              if (name.isNotEmpty) {
                context.read<PlayerProvider>().createPlaylist(name);
                Navigator.pop(ctx);
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }

  void _showDeleteDialog(
    BuildContext context,
    PlayerProvider player,
    Playlist playlist,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Delete playlist?'),
        content: Text('Remove "${playlist.name}" from your library?'),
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
              player.deletePlaylist(playlist);
              Navigator.pop(ctx);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }
}
