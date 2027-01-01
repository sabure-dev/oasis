import 'package:flutter/material.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/services/storage_backend.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:provider/provider.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({super.key});

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  final TextEditingController _searchController = TextEditingController();
  List<Track> _tracks = [];
  String _query = '';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDownloads();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDownloads() async {
    final tracks = context.read<PlayerProvider>().getDownloadedTracks();
    final validTracks = <Track>[];
    for (final track in tracks) {
      if (track.localPath != null && await localFileExists(track.localPath!)) {
        validTracks.add(track);
      }
    }
    if (mounted) {
      setState(() {
        _tracks = validTracks;
        _isLoading = false;
      });
    }
  }

  Future<void> _deleteTrack(Track track) async {
    await context.read<PlayerProvider>().removeDownload(track);
    await _loadDownloads();
  }

  Future<void> _deleteAll() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Delete all downloads?'),
        content: const Text(
          'All offline audio files will be removed from this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: OasisPalette.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete all'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await context.read<PlayerProvider>().clearAllDownloads();
      await _loadDownloads();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All downloads deleted')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();
    final trimmed = _query.trim().toLowerCase();
    final filtered = trimmed.isEmpty
        ? _tracks
        : _tracks.where((t) {
            return t.title.toLowerCase().contains(trimmed) ||
                t.artist.toLowerCase().contains(trimmed) ||
                t.album.toLowerCase().contains(trimmed);
          }).toList();

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        title: const Text('Downloads'),
        actions: [
          if (_tracks.isNotEmpty)
            IconButton(
              tooltip: 'Delete all',
              icon: const Icon(Icons.delete_sweep_rounded),
              onPressed: _deleteAll,
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _tracks.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 120),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.offline_pin_outlined,
                          size: 56,
                          color: p.textTertiary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'No downloads yet',
                          style: OasisText.subtitle
                              .copyWith(color: p.textSecondary),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (v) => setState(() => _query = v),
                        style: TextStyle(color: p.textPrimary, fontSize: 14.5),
                        decoration: InputDecoration(
                          hintText: 'Search downloads...',
                          hintStyle: TextStyle(
                            color: p.textTertiary,
                            fontSize: 14,
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            color: p.textSecondary,
                            size: 20,
                          ),
                          suffixIcon: _query.isNotEmpty
                              ? IconButton(
                                  tooltip: 'Clear search',
                                  icon: Icon(
                                    Icons.close_rounded,
                                    color: p.textTertiary,
                                    size: 18,
                                  ),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _query = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: p.surface,
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          border: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(OasisRadii.pill),
                            borderSide: BorderSide(color: p.border),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(OasisRadii.pill),
                            borderSide: BorderSide(color: p.border),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius:
                                BorderRadius.circular(OasisRadii.pill),
                            borderSide: BorderSide(color: p.accent, width: 1.4),
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 120),
                                child: Text(
                                  'No matching downloads',
                                  style: OasisText.subtitle
                                      .copyWith(color: p.textSecondary),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                2,
                                12,
                                150,
                              ),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final track = filtered[index];
                                final isCurrent =
                                    player.currentTrack?.id == track.id;
                                return TrackTile(
                                  track: track,
                                  isCurrent: isCurrent,
                                  isPlaying: isCurrent && player.isPlaying,
                                  onTap: () =>
                                      player.play(track, playlist: filtered),
                                  trailing: IconButton(
                                    tooltip: 'Remove download',
                                    constraints: const BoxConstraints(
                                      minWidth: 34,
                                      minHeight: 34,
                                    ),
                                    padding: const EdgeInsets.all(6),
                                    visualDensity: VisualDensity.compact,
                                    icon: Icon(
                                      Icons.delete_outline_rounded,
                                      color: p.textSecondary,
                                      size: 20,
                                    ),
                                    onPressed: () => _deleteTrack(track),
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
