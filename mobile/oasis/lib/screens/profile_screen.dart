import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oasis/providers/auth_provider.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/providers/theme_provider.dart';
import 'package:oasis/screens/downloads_screen.dart';
import 'package:oasis/screens/theme_selection_screen.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/services/app_updater.dart';
import 'package:oasis/services/audio_cache.dart';
import 'package:oasis/services/browser_redirect.dart';
import 'package:oasis/services/playlist_io.dart';
import 'package:oasis/services/storage_backend.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/equalizer_sheet.dart';
import 'package:oasis/widgets/glass_card.dart';
import 'package:oasis/widgets/update_dialog.dart';
import 'package:provider/provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  String _cacheSize = 'Calculating...';
  String _songsCount = '';
  int _webCachedCount = 0;
  String _versionLabel = '1.0.0+1';

  @override
  void initState() {
    super.initState();
    _calculateDownloadsSize();
    _refreshWebCacheCount();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final label = await getInstalledVersionLabel();
    if (mounted) setState(() => _versionLabel = label);
  }

  Future<void> _refreshWebCacheCount() async {
    if (!supportsWebAudioCache) return;
    final count = await countCachedAudio();
    if (!mounted) return;
    setState(() => _webCachedCount = count);
  }

  String _formatListeningTime(int totalSec) {
    if (totalSec <= 0) return '0m';
    final hrs = totalSec ~/ 3600;
    final mins = (totalSec % 3600) ~/ 60;
    if (hrs > 0) return '${hrs}h ${mins}m';
    return mins > 0 ? '${mins}m' : '${totalSec}s';
  }

  Future<void> _calculateDownloadsSize() async {
    final downloadedTracks =
        context.read<PlayerProvider>().getDownloadedTracks();
    int totalBytes = 0;
    int count = 0;
    for (final track in downloadedTracks) {
      if (track.localPath != null && await localFileExists(track.localPath!)) {
        totalBytes += await localFileLength(track.localPath!);
        count++;
      }
    }
    if (!mounted) return;
    setState(() {
      if (count == 0) {
        _cacheSize = 'No downloads';
        _songsCount = '';
      } else {
        _cacheSize = '${(totalBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
        _songsCount = ' · $count tracks';
      }
    });
  }

  Future<void> _handleLogout(BuildContext context) async {
    final playerProvider = context.read<PlayerProvider>();
    final authProvider = context.read<AuthProvider>();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    try {
      await playerProvider.clearDataOnLogout();
      await authProvider.logout();
    } finally {
      if (context.mounted && Navigator.canPop(context)) {
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final auth = context.watch<AuthProvider>();
    final theme = context.watch<ThemeProvider>().currentTheme;
    final user = auth.currentUser;
    final isWide = MediaQuery.sizeOf(context).width >= 720;
    final hPad = isWide ? 32.0 : 20.0;

    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(hPad, isWide ? 44 : 40, hPad, 160),
          children: [
            Consumer<PlayerProvider>(
              builder: (context, pp, _) => GlassCard(
                borderRadius: OasisRadii.xl,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _StatPill(
                      label: 'Playlists',
                      value: '${pp.playlists.length}',
                      color: p.accent,
                    ),
                    _StatPill(
                      label: 'Artists',
                      value: '${pp.savedArtists.length}',
                      color: p.accent,
                    ),
                    _StatPill(
                      label: 'Albums',
                      value: '${pp.savedAlbums.length}',
                      color: p.accent,
                    ),
                    _StatPill(
                      label: 'Uploads',
                      value: '${pp.uploadedTracks.length}',
                      color: p.accent,
                    ),
                    _StatPill(
                      label: 'Recent',
                      value: '${pp.recentTracks.length}',
                      color: p.accent,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            GlassCard(
              borderRadius: OasisRadii.xl,
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.accent,
                    ),
                    child: Center(
                      child: Text(
                        (user?.username.isNotEmpty ?? false)
                            ? user!.username[0].toUpperCase()
                            : 'O',
                        style: TextStyle(
                          color: p.onAccent,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.username ??
                              (auth.isOffline ? 'Offline Mode' : 'Loading...'),
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          user?.email ?? '',
                          style: OasisText.subtitle
                              .copyWith(color: p.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: (auth.isOffline
                              ? Colors.amber
                              : OasisPalette.success)
                          .withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(OasisRadii.pill),
                    ),
                    child: Text(
                      auth.isOffline ? 'Offline' : 'Synced',
                      style: TextStyle(
                        color: auth.isOffline
                            ? Colors.amber.shade700
                            : OasisPalette.success,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            Consumer<PlayerProvider>(
              builder: (context, pp, _) {
                final topArtists = pp.topArtists;
                if (pp.totalPlays == 0 && pp.totalListeningSeconds == 0) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(bottom: 20),
                  child: GlassCard(
                    borderRadius: OasisRadii.xl,
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'LISTENING STATS',
                          style:
                              OasisText.eyebrow.copyWith(color: p.textTertiary),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _StatPill(
                                label: 'Time listened',
                                value: _formatListeningTime(
                                  pp.totalListeningSeconds,
                                ),
                                color: p.accent,
                              ),
                            ),
                            Expanded(
                              child: _StatPill(
                                label: 'Total plays',
                                value: '${pp.totalPlays}',
                                color: p.accent,
                              ),
                            ),
                          ],
                        ),
                        if (topArtists.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: topArtists.map((entry) {
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: p.accent.withValues(alpha: 0.12),
                                  borderRadius:
                                      BorderRadius.circular(OasisRadii.pill),
                                ),
                                child: Text(
                                  '${entry.key} · ${entry.value}',
                                  style: TextStyle(
                                    color: p.textPrimary,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 6),
            const OasisSectionHeader(title: 'Storage & Data'),
            const SizedBox(height: 10),
            GlassCard(
              borderRadius: OasisRadii.xl,
              child: Column(
                children: [
                  _SettingsRow(
                    icon: Icons.offline_pin_outlined,
                    title: 'Downloads',
                    subtitle: supportsWebAudioCache
                        ? '$_webCachedCount cached in browser'
                        : '$_cacheSize$_songsCount',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const DownloadsScreen(),
                      ),
                    ).then((_) {
                      _calculateDownloadsSize();
                      _refreshWebCacheCount();
                    }),
                  ),
                  if (supportsWebAudioCache && _webCachedCount > 0) ...[
                    Divider(color: p.border, height: 1),
                    _SettingsRow(
                      icon: Icons.cleaning_services_outlined,
                      title: 'Clear browser audio cache',
                      subtitle: '$_webCachedCount offline tracks cached',
                      onTap: () async {
                        await clearCachedAudio();
                        await _refreshWebCacheCount();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Cleared browser audio cache'),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                  Divider(color: p.border, height: 1),
                  _SettingsRow(
                    icon: Icons.file_download_outlined,
                    title: 'Export playlists',
                    subtitle: 'Backup all playlists to JSON',
                    onTap: () async {
                      final json = context
                          .read<PlayerProvider>()
                          .exportAllPlaylistsJson();
                      if (supportsFileDownload) {
                        await downloadTextFile('oasis_playlists.json', json);
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Exported oasis_playlists.json'),
                            ),
                          );
                        }
                      } else {
                        await Clipboard.setData(ClipboardData(text: json));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Playlists JSON copied'),
                            ),
                          );
                        }
                      }
                    },
                  ),
                  Divider(color: p.border, height: 1),
                  _SettingsRow(
                    icon: Icons.file_upload_outlined,
                    title: 'Import playlists',
                    subtitle: 'Restore playlists from JSON',
                    onTap: () async {
                      if (supportsFileDownload) {
                        final raw = await pickJsonTextFile();
                        if (raw == null || raw.isEmpty || !context.mounted) {
                          return;
                        }
                        try {
                          final count = await context
                              .read<PlayerProvider>()
                              .importPlaylistsFromJson(raw);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  'Imported $count ${count == 1 ? 'playlist' : 'playlists'}',
                                ),
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Import failed: $e')),
                            );
                          }
                        }
                      } else {
                        _showPasteImportDialog(context);
                      }
                    },
                  ),
                  Divider(color: p.border, height: 1),
                  _SettingsRow(
                    icon: Icons.history_rounded,
                    title: 'Clear listening history',
                    subtitle: 'Reset recently played tracks',
                    onTap: () => _showClearHistoryDialog(context),
                  ),
                  Divider(color: p.border, height: 1),
                  _SettingsRow(
                    icon: Icons.qr_code_scanner_rounded,
                    title: 'Approve desktop sign-in',
                    subtitle: 'Enter 6-character QR code from another device',
                    onTap: () => _showApproveQrDialog(context),
                  ),
                  Divider(color: p.border, height: 1),
                  _SettingsRow(
                    icon: Icons.keyboard_rounded,
                    title: 'Keyboard shortcuts',
                    subtitle: 'Playback & navigation hotkeys',
                    onTap: () => _showShortcutsDialog(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            const OasisSectionHeader(title: 'Preferences'),
            const SizedBox(height: 10),
            GlassCard(
              borderRadius: OasisRadii.xl,
              child: Column(
                children: [
                  _SettingsRow(
                    icon: Icons.palette_outlined,
                    title: 'Appearance',
                    subtitle: theme.name,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 14,
                          height: 14,
                          decoration: BoxDecoration(
                            color: p.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: p.textTertiary,
                        ),
                      ],
                    ),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const ThemeSelectionScreen(),
                      ),
                    ),
                  ),
                  Divider(color: p.border, height: 1),
                  _SettingsRow(
                    icon: Icons.tune_rounded,
                    title: 'Equalizer',
                    subtitle: '5-band presets & Bass Boost',
                    onTap: () => EqualizerSheet.show(context),
                  ),
                  Divider(color: p.border, height: 1),
                  Consumer<PlayerProvider>(
                    builder: (context, pp, _) => Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.graphic_eq_rounded,
                                size: 20,
                                color: p.textSecondary,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  'Crossfade',
                                  style: OasisText.body.copyWith(
                                    color: p.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                pp.crossfadeSeconds == 0
                                    ? 'Off'
                                    : '${pp.crossfadeSeconds}s',
                                style: OasisText.caption.copyWith(
                                  color: p.accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          Slider(
                            value: pp.crossfadeSeconds.toDouble(),
                            min: 0,
                            max: 8,
                            divisions: 8,
                            activeColor: p.accent,
                            onChanged: (v) =>
                                pp.setCrossfadeSeconds(v.round()),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (supportsInAppApkUpdate) ...[
                    Divider(color: p.border, height: 1),
                    _SettingsRow(
                      icon: Icons.system_update_rounded,
                      title: 'Check for updates',
                      subtitle: 'Installed: v$_versionLabel',
                      onTap: () => OasisUpdateDialog.checkAndPrompt(
                        context,
                        silent: false,
                      ),
                    ),
                  ],
                  Divider(color: p.border, height: 1),
                  _SettingsRow(
                    icon: Icons.bug_report_outlined,
                    title: 'Report a bug / Feedback',
                    subtitle: 'Opens GitHub Issues with app version',
                    onTap: () => _openBugReport(context),
                  ),
                  Divider(color: p.border, height: 1),
                  _SettingsRow(
                    icon: Icons.info_outline_rounded,
                    title: 'About Oasis',
                    subtitle: 'v$_versionLabel · Powered by Internet Archive',
                    onTap: () => _showAboutDialog(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            SizedBox(
              height: 50,
              child: OutlinedButton.icon(
                onPressed: () => _showLogoutDialog(context),
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text('Sign out'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: OasisPalette.danger,
                  side: BorderSide(
                    color: OasisPalette.danger.withValues(alpha: 0.4),
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(OasisRadii.lg),
                  ),
                ),
              ),
            ),
            if (auth.isAuthenticated) ...[
              const SizedBox(height: 12),
              Center(
                child: TextButton.icon(
                  onPressed: () => _showDeleteAccountDialog(context),
                  icon: Icon(
                    Icons.delete_forever_outlined,
                    size: 17,
                    color: p.textTertiary,
                  ),
                  label: Text(
                    'Delete account',
                    style: TextStyle(
                      color: p.textTertiary,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _openBugReport(BuildContext context) {
    final player = context.read<PlayerProvider>();
    final platform = kIsWeb ? 'Web' : defaultTargetPlatform.name;
    final lastErr = player.lastError?.trim() ?? '';
    final body = [
      '### Description',
      'What happened?',
      '',
      '### Environment',
      '- App version: v$_versionLabel',
      '- Platform: $platform',
      if (lastErr.isNotEmpty) '- Last player error: `$lastErr`',
    ].join('\n');
    final uri = Uri.https(
      'github.com',
      '/sabure-dev/oasis/issues/new',
      {
        'title': '[v$_versionLabel] ',
        'body': body,
      },
    );
    openExternalUrl(uri.toString());
  }

  void _showDeleteAccountDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Delete account permanently?'),
        content: const Text(
          'Your account, synced library, and server-side playlists will be permanently deleted. Local audio files on your device are not affected.',
        ),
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
            onPressed: () async {
              Navigator.pop(ctx);
              final playerProvider = context.read<PlayerProvider>();
              final authProvider = context.read<AuthProvider>();
              try {
                await authProvider.deleteAccount();
                await playerProvider.clearDataOnLogout();
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Could not delete account: ${e.toString().replaceFirst('Exception: ', '')}',
                      ),
                    ),
                  );
                }
              }
            },
            child: const Text('Delete account'),
          ),
        ],
      ),
    );
  }

  void _showApproveQrDialog(BuildContext context) {
    final p = context.oasis;
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Approve device sign-in'),
        content: SizedBox(
          width: 300,
          child: TextField(
            controller: ctrl,
            textCapitalization: TextCapitalization.characters,
            style: TextStyle(
              color: p.textPrimary,
              letterSpacing: 3,
              fontWeight: FontWeight.w700,
            ),
            decoration: const InputDecoration(
              labelText: '6-character code',
              hintText: 'A7K9M2',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final code = ctrl.text.trim();
              if (code.isEmpty) return;
              Navigator.pop(ctx);
              try {
                await ApiService.instance.approveQrLogin(code);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Device approved! Signing in...'),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        e.toString().replaceFirst('Exception: ', ''),
                      ),
                    ),
                  );
                }
              }
            },
            child: const Text('Approve'),
          ),
        ],
      ),
    ).whenComplete(ctrl.dispose);
  }

  void _showPasteImportDialog(BuildContext context) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Import playlists JSON'),
        content: SizedBox(
          width: 340,
          child: TextField(
            controller: ctrl,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: 'Paste exported JSON here...',
            ),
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
              try {
                final count = await context
                    .read<PlayerProvider>()
                    .importPlaylistsFromJson(ctrl.text);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Imported $count ${count == 1 ? 'playlist' : 'playlists'}',
                      ),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Import failed: $e')),
                  );
                }
              }
            },
            child: const Text('Import'),
          ),
        ],
      ),
    ).whenComplete(ctrl.dispose);
  }

  void _showClearHistoryDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Clear history?'),
        content: const Text('This removes all recently listened tracks.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await context.read<PlayerProvider>().clearHistory();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Listening history cleared')),
                );
              }
            },
            child: const Text('Clear'),
          ),
        ],
      ),
    );
  }

  void _showLogoutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Sign out?'),
        content: const Text('Your local cache and downloads will be cleared.'),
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
              Navigator.pop(ctx);
              _handleLogout(context);
            },
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  void _showShortcutsDialog(BuildContext context) {
    final p = context.oasis;
    const items = [
      ('Space', 'Play / Pause'),
      ('← / →', 'Seek −10s / +10s'),
      ('M', 'Mute / Unmute'),
      ('N / P', 'Next / Previous track'),
      ('L', 'Like current track'),
      ('S', 'Toggle shuffle'),
      ('R', 'Cycle repeat mode'),
      ('[ / ]', 'Speed −0.1× / +0.1×'),
    ];
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('Keyboard shortcuts'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: items
              .map(
                (pair) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        pair.$2,
                        style: TextStyle(color: p.textSecondary, fontSize: 13.5),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: p.surfaceSoft,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          pair.$1,
                          style: TextStyle(
                            color: p.textPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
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

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => buildOasisDialog(
        context,
        title: const Text('About Oasis'),
        content: const Text(
          'Oasis v1.0.0\n\nOpen music player powered by the Internet Archive Audio API.',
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

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  const _SettingsRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.trailing,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OasisRadii.xl),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(icon, color: p.textSecondary, size: 22),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: OasisText.body.copyWith(color: p.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: OasisText.caption.copyWith(color: p.textTertiary),
                    ),
                  ],
                ),
              ),
              trailing ??
                  Icon(Icons.chevron_right_rounded, color: p.textTertiary),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  final String label;
  final String value;
  final Color color;

  const _StatPill({
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 20,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: OasisText.caption.copyWith(
            color: p.textTertiary,
            fontSize: 11,
          ),
        ),
      ],
    );
  }
}
