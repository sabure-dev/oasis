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
  List<Track> _tracks = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadDownloads();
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
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 120),
                  itemCount: _tracks.length,
                  itemBuilder: (context, index) {
                    final track = _tracks[index];
                    final isCurrent = player.currentTrack?.id == track.id;
                    return TrackTile(
                      track: track,
                      isCurrent: isCurrent,
                      isPlaying: isCurrent && player.isPlaying,
                      onTap: () => player.play(track, playlist: _tracks),
                      trailing: IconButton(
                        tooltip: 'Remove download',
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: p.textSecondary,
                        ),
                        onPressed: () => _deleteTrack(track),
                      ),
                    );
                  },
                ),
    );
  }
}
