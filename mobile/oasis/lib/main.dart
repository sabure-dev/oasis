import 'dart:async';
import 'dart:ui';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:oasis/models/playlist.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/auth_provider.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/providers/theme_provider.dart';
import 'package:oasis/screens/home_screen.dart';
import 'package:oasis/screens/library_screen.dart';
import 'package:oasis/screens/login_screen.dart';
import 'package:oasis/screens/player_screen.dart';
import 'package:oasis/screens/playlist_screen.dart';
import 'package:oasis/screens/profile_screen.dart';
import 'package:oasis/screens/search_screen.dart';
import 'package:oasis/screens/theme_selection_screen.dart';
import 'package:oasis/screens/verification_screen.dart';
import 'package:oasis/services/audio_player_handler.dart';
import 'package:oasis/services/local_store.dart';
import 'package:oasis/services/notification_permission.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/album_sheet.dart';
import 'package:oasis/widgets/artist_sheet.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:oasis/widgets/update_dialog.dart';
import 'package:provider/provider.dart';

late AudioHandler audioHandler;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final store = LocalStore();
  await store.init();

  audioHandler = await AudioService.init(
    builder: () => AudioPlayerHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.oasis.music.channel.audio.v2',
      androidNotificationChannelName: 'Oasis Music',
      androidNotificationChannelDescription:
          'Background playback controls with skip, pause, and like',
      androidNotificationIcon: 'drawable/ic_notification',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      androidShowNotificationBadge: false,
    ),
  );

  final themeProvider = ThemeProvider(store: store);
  await themeProvider.initialize();
  final authProvider = AuthProvider();

  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(requestNotificationPermissionIfNeeded());
  });

  runApp(
    MainApp(
      store: store,
      themeProvider: themeProvider,
      authProvider: authProvider,
      audioHandler: audioHandler,
    ),
  );
}

class MainApp extends StatelessWidget {
  final LocalStore store;
  final ThemeProvider themeProvider;
  final AuthProvider authProvider;
  final AudioHandler audioHandler;

  const MainApp({
    super.key,
    required this.store,
    required this.themeProvider,
    required this.authProvider,
    required this.audioHandler,
  });

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider<PlayerProvider>(
          create: (_) => PlayerProvider(
            store: store,
            audioHandler: audioHandler,
          ),
        ),
        ChangeNotifierProvider<ThemeProvider>.value(value: themeProvider),
        ChangeNotifierProvider<AuthProvider>.value(value: authProvider),
      ],
      child: Consumer2<ThemeProvider, AuthProvider>(
        builder: (context, theme, auth, _) {
          final palette = OasisPalette.fromTheme(theme.currentTheme);
          final brightness =
              palette.isDark ? Brightness.dark : Brightness.light;

          return MaterialApp(
            title: 'Oasis',
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              fontFamily: 'Manrope',
              brightness: brightness,
              scaffoldBackgroundColor: palette.background,
              canvasColor: palette.background,
              primaryColor: palette.accent,
              extensions: [palette],
              colorScheme: ColorScheme.fromSeed(
                seedColor: palette.accent,
                brightness: brightness,
                primary: palette.accent,
                onPrimary: palette.onAccent,
                surface: palette.surface,
                onSurface: palette.textPrimary,
                error: OasisPalette.danger,
              ),
              appBarTheme: AppBarTheme(
                backgroundColor: Colors.transparent,
                foregroundColor: palette.textPrimary,
                elevation: 0,
                scrolledUnderElevation: 0,
              ),
              snackBarTheme: SnackBarThemeData(
                backgroundColor: palette.surface,
                contentTextStyle: TextStyle(color: palette.textPrimary),
                behavior: SnackBarBehavior.floating,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(OasisRadii.md),
                  side: BorderSide(color: palette.border),
                ),
              ),
              textSelectionTheme: TextSelectionThemeData(
                cursorColor: palette.accent,
                selectionColor: palette.accent.withValues(alpha: 0.25),
                selectionHandleColor: palette.accent,
              ),
              inputDecorationTheme: InputDecorationTheme(
                labelStyle: TextStyle(color: palette.textSecondary),
                hintStyle: TextStyle(color: palette.textTertiary),
              ),
              useMaterial3: true,
              pageTransitionsTheme: const PageTransitionsTheme(
                builders: {
                  TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
                  TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
                },
              ),
            ),
            home: _buildHome(auth, palette),
          );
        },
      ),
    );
  }

  Widget _buildHome(AuthProvider auth, OasisPalette p) {
    if (auth.isLoading) {
      return Scaffold(
        backgroundColor: p.background,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (!auth.isAuthenticated) {
      return const LoginScreen();
    }

    if (auth.currentUser == null) {
      if (auth.isOffline) return const AppShell();
      return Scaffold(
        backgroundColor: p.background,
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (auth.currentUser!.isVerified) {
      return const AppShell();
    }
    return const VerificationScreen();
  }
}

class _NavItem {
  final String label;
  final IconData icon;
  final IconData activeIcon;

  const _NavItem(this.label, this.icon, this.activeIcon);
}

const _navItems = [
  _NavItem('Home', Icons.home_outlined, Icons.home_rounded),
  _NavItem('Explore', Icons.explore_outlined, Icons.explore_rounded),
  _NavItem('Library', Icons.library_music_outlined, Icons.library_music_rounded),
  _NavItem('Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;
  int _tabDirection = 1;
  Playlist? _openPlaylist;
  bool _showRightPanel = false;
  bool _hadTrack = false;
  bool _volumeExpanded = false;
  final ValueNotifier<int> _libraryTab = ValueNotifier<int>(0);
  final ValueNotifier<String?> _searchQuery = ValueNotifier<String?>(null);

  static ValueChanged<String>? onRequestArtistSearch;

  @override
  void initState() {
    super.initState();
    onRequestArtistSearch = _jumpToArtistSearch;
    ArtistSheet.onExplore = _jumpToArtistSearch;
    PlayerScreen.onSearchArtist = _openArtistSheet;
    PlaylistScreen.onDesktopOpen = _openPlaylistInShell;
    HardwareKeyboard.instance.addHandler(_handleGlobalKey);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final player = context.read<PlayerProvider>();
      player.setAuthenticated(true);
      player.loadUploadedTracks();
      OasisUpdateDialog.checkAndPrompt(context, silent: true);
    });
  }

  @override
  void dispose() {
    if (onRequestArtistSearch == _jumpToArtistSearch) {
      onRequestArtistSearch = null;
    }
    if (ArtistSheet.onExplore == _jumpToArtistSearch) {
      ArtistSheet.onExplore = null;
    }
    if (PlayerScreen.onSearchArtist == _openArtistSheet) {
      PlayerScreen.onSearchArtist = null;
    }
    if (PlaylistScreen.onDesktopOpen == _openPlaylistInShell) {
      PlaylistScreen.onDesktopOpen = null;
    }
    HardwareKeyboard.instance.removeHandler(_handleGlobalKey);
    _libraryTab.dispose();
    _searchQuery.dispose();
    super.dispose();
  }

  void _openPlaylistInShell(Playlist playlist) {
    if (!mounted) return;
    setState(() {
      _tabDirection = 1;
      _openPlaylist = playlist;
    });
  }

  void _openArtistSheet(String artist) {
    final q = artist.trim();
    if (q.isEmpty || !mounted) return;
    final player = context.read<PlayerProvider>();
    final saved = player.savedArtists.where(
      (a) => a.title.trim().toLowerCase() == q.toLowerCase(),
    );
    final match = saved.isNotEmpty ? saved.first : null;
    final current = player.currentTrack;
    final cover = match?.coverUrl ??
        (current != null &&
                current.artist.trim().toLowerCase() == q.toLowerCase()
            ? current.albumCover
            : '');
    ArtistSheet.show(
      context,
      artistName: q,
      coverUrl: cover,
      fallbackTracks: match?.sampleTracks ??
          (current != null &&
                  current.artist.trim().toLowerCase() == q.toLowerCase()
              ? [current]
              : const []),
      onExploreArtist: _jumpToArtistSearch,
    );
  }

  void _jumpToArtistSearch(String artist) {
    final q = artist.trim();
    if (q.isEmpty || !mounted) return;
    setState(() {
      _tabDirection = 1 >= _selectedIndex ? 1 : -1;
      _openPlaylist = null;
      _selectedIndex = 1;
    });
    _searchQuery.value = q;
  }

  bool _isEditingText() {
    final ctx = FocusManager.instance.primaryFocus?.context;
    if (ctx == null) return false;
    return ctx.widget is EditableText ||
        ctx.findAncestorStateOfType<EditableTextState>() != null;
  }

  bool _handleGlobalKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;

    final kb = HardwareKeyboard.instance;
    if (kb.isMetaPressed || kb.isControlPressed || kb.isAltPressed) {
      return false;
    }

    // Only skip hotkeys when focus is actually inside a text input
    if (_isEditingText()) return false;

    final player = context.read<PlayerProvider>();
    if (player.currentTrack == null) return false;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.space) {
      player.isPlaying ? player.pause() : player.resume();
      return true;
    }
    if (key == LogicalKeyboardKey.arrowRight) {
      player.skipBy(const Duration(seconds: 10));
      return true;
    }
    if (key == LogicalKeyboardKey.arrowLeft) {
      player.skipBy(const Duration(seconds: -10));
      return true;
    }
    if (key == LogicalKeyboardKey.keyM) {
      player.toggleMute();
      return true;
    }
    if (key == LogicalKeyboardKey.keyN) {
      player.playNext();
      return true;
    }
    if (key == LogicalKeyboardKey.keyP) {
      player.playPrevious();
      return true;
    }
    if (key == LogicalKeyboardKey.keyL) {
      final t = player.currentTrack;
      if (t != null) player.toggleFavorite(t);
      return true;
    }
    if (key == LogicalKeyboardKey.keyS) {
      player.toggleShuffle();
      return true;
    }
    if (key == LogicalKeyboardKey.keyR) {
      player.cycleLoopMode();
      return true;
    }
    if (key == LogicalKeyboardKey.bracketRight) {
      player.setPlaybackRate(player.playbackRate + 0.1);
      return true;
    }
    if (key == LogicalKeyboardKey.bracketLeft) {
      player.setPlaybackRate(player.playbackRate - 0.1);
      return true;
    }
    return false;
  }

  void _selectTab(int index) {
    if (_selectedIndex == index && _openPlaylist == null) return;
    setState(() {
      _tabDirection = _openPlaylist != null
          ? -1
          : (index >= _selectedIndex ? 1 : -1);
      _openPlaylist = null;
      _selectedIndex = index;
    });
  }

  void _openLibrarySection(int tabIndex) {
    _libraryTab.value = tabIndex;
    setState(() {
      _tabDirection = _openPlaylist != null
          ? -1
          : (2 >= _selectedIndex ? 1 : -1);
      _openPlaylist = null;
      _selectedIndex = 2;
    });
  }

  void _openItemTracks(Track item) {
    final identifier = item.identifier ?? item.id;
    AlbumTracklistSheet.show(
      context,
      title: item.title,
      artist: item.artist,
      coverUrl: item.albumCover,
      identifier: identifier,
      releaseDate: item.releaseDate,
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final themeName = context.watch<ThemeProvider>().currentTheme.name;
    final pages = [
      HomeScreen(
        onNavigateTab: _selectTab,
        onOpenItemTracks: _openItemTracks,
      ),
      SearchScreen(externalQuery: _searchQuery),
      LibraryScreen(tabNotifier: _libraryTab),
      const ProfileScreen(),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isDesktop = constraints.maxWidth >= 900;
        final canShowRight = constraints.maxWidth >= 1180;
        final hasTrack = context.watch<PlayerProvider>().currentTrack != null;
        if (hasTrack && !_hadTrack) {
          _hadTrack = true;
          if (!_showRightPanel) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_showRightPanel) {
                setState(() => _showRightPanel = true);
              }
            });
          }
        } else if (!hasTrack && _hadTrack) {
          _hadTrack = false;
        }

        if (isDesktop) {
          return Scaffold(
            backgroundColor: p.background,
            body: Stack(
              children: [
                Column(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          _DesktopSidebar(
                            selectedIndex: _openPlaylist != null
                                ? -1
                                : _selectedIndex,
                            activePlaylistId: _openPlaylist?.id,
                            themeName: themeName,
                            onSelect: _selectTab,
                            onOpenLibrarySection: _openLibrarySection,
                            onOpenItemTracks: _openItemTracks,
                          ),
                          Expanded(
                            child: ClipRect(
                              child: ColoredBox(
                                color: p.background,
                                child: TweenAnimationBuilder<double>(
                                  key: ValueKey(
                                    _openPlaylist != null
                                        ? 'desk_pl_${_openPlaylist!.id}'
                                        : 'desk_tab_$_selectedIndex',
                                  ),
                                  tween: Tween<double>(
                                    begin:
                                        MediaQuery.disableAnimationsOf(context)
                                            ? 1.0
                                            : 0.0,
                                    end: 1.0,
                                  ),
                                  duration: const Duration(milliseconds: 340),
                                  curve: Curves.easeOutQuart,
                                  builder: (_, v, child) {
                                    final slideX =
                                        (1.0 - v) * 26.0 * _tabDirection;
                                    final scale = 0.986 + 0.014 * v;
                                    return Opacity(
                                      opacity: v.clamp(0.0, 1.0),
                                      child: Transform.translate(
                                        offset: Offset(slideX, 0),
                                        child: Transform.scale(
                                          scale: scale,
                                          alignment: Alignment.center,
                                          child: child,
                                        ),
                                      ),
                                    );
                                  },
                                  child: _openPlaylist != null
                                      ? PlaylistScreen(
                                          key: ValueKey(
                                            'embedded_${_openPlaylist!.id}',
                                          ),
                                          playlist: _openPlaylist!,
                                          embedded: true,
                                          onBack: () => setState(() {
                                            _tabDirection = -1;
                                            _openPlaylist = null;
                                          }),
                                        )
                                      : IndexedStack(
                                          index: _selectedIndex,
                                          children: pages,
                                        ),
                                ),
                              ),
                            ),
                          ),
                          AnimatedContainer(
                            duration: MediaQuery.disableAnimationsOf(context)
                                ? Duration.zero
                                : const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                            width: (canShowRight && _showRightPanel) ? 304 : 0,
                            child: ClipRect(
                              child: OverflowBox(
                                alignment: Alignment.topLeft,
                                minWidth: 304,
                                maxWidth: 304,
                                child: AnimatedOpacity(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                          ? Duration.zero
                                          : const Duration(milliseconds: 200),
                                  opacity:
                                      (canShowRight && _showRightPanel) ? 1 : 0,
                                  child: _NowPlayingRail(
                                    onClose: () =>
                                        setState(() => _showRightPanel = false),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _DesktopTransportBar(
                      showQueueToggle: canShowRight,
                      queueOpen: _showRightPanel,
                      onToggleQueue: () =>
                          setState(() => _showRightPanel = !_showRightPanel),
                    ),
                  ],
                ),
                if (_volumeExpanded)
                  Positioned.fill(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => setState(() => _volumeExpanded = false),
                      child: const SizedBox.expand(),
                    ),
                  ),
                if (_volumeExpanded || hasTrack)
                  Positioned(
                    right: 68,
                    bottom: 20,
                    child: Consumer<PlayerProvider>(
                      builder: (_, player, __) => MorphVolumeControl(
                        volume: player.volume,
                        onVolumeChanged: player.setVolume,
                        expanded: _volumeExpanded,
                        onExpandedChanged: (v) =>
                            setState(() => _volumeExpanded = v),
                        onDarkSurface: p.isDark,
                      ),
                    ),
                  ),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: p.background,
          extendBody: true,
          body: ClipRect(
            child: TweenAnimationBuilder<double>(
              key: ValueKey('mob_tab_$_selectedIndex'),
              tween: Tween<double>(
                begin: MediaQuery.disableAnimationsOf(context) ? 1.0 : 0.0,
                end: 1.0,
              ),
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutQuart,
              builder: (_, v, child) => Opacity(
                opacity: v.clamp(0.0, 1.0),
                child: Transform.translate(
                  offset: Offset((1.0 - v) * 24.0 * _tabDirection, 0),
                  child: child,
                ),
              ),
              child: IndexedStack(index: _selectedIndex, children: pages),
            ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const PlayerScreen(),
                  if (hasTrack) const SizedBox(height: 8),
                  _FloatingBottomNav(
                    selectedIndex: _selectedIndex,
                    onSelect: _selectTab,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DesktopSidebar extends StatefulWidget {
  final int selectedIndex;
  final String? activePlaylistId;
  final String themeName;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onOpenLibrarySection;
  final ValueChanged<Track> onOpenItemTracks;

  const _DesktopSidebar({
    required this.selectedIndex,
    this.activePlaylistId,
    required this.themeName,
    required this.onSelect,
    required this.onOpenLibrarySection,
    required this.onOpenItemTracks,
  });

  @override
  State<_DesktopSidebar> createState() => _DesktopSidebarState();
}

class _DesktopSidebarState extends State<_DesktopSidebar> {
  bool _playlistsOpen = true;
  bool _artistsOpen = true;
  bool _albumsOpen = true;
  bool _uploadsOpen = true;

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();
    final playlists = player.playlists;
    final artists = player.savedArtists;
    final albums = player.savedAlbums;
    final uploads = player.uploadedTracks;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedContainer(
      duration: reducedMotion
          ? Duration.zero
          : const Duration(milliseconds: 260),
      width: 248,
      decoration: BoxDecoration(
        color: p.rail,
        border: Border(right: BorderSide(color: p.border)),
      ),
      padding: const EdgeInsets.fromLTRB(14, 22, 14, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                OasisLogoMark(size: 30, accent: p.accent),
                const SizedBox(width: 12),
                Text(
                  'oasis',
                  style: OasisText.brand.copyWith(color: p.textPrimary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          for (var i = 0; i < _navItems.length; i++) ...[
            _SidebarNavTile(
              item: _navItems[i],
              selected: widget.selectedIndex == i,
              onTap: () => widget.onSelect(i),
            ),
            const SizedBox(height: 3),
          ],
          const SizedBox(height: 14),
          Divider(color: p.border, height: 1),
          const SizedBox(height: 10),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                // --- PLAYLISTS ---
                _SidebarSectionHeader(
                  label: 'PLAYLISTS',
                  count: playlists.length,
                  expanded: _playlistsOpen,
                  onToggle: () =>
                      setState(() => _playlistsOpen = !_playlistsOpen),
                  onOpenTab: () => widget.onOpenLibrarySection(0),
                  trailing: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => _showQuickCreate(context),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.add_rounded,
                        size: 17,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !_playlistsOpen
                      ? const SizedBox.shrink()
                      : Column(
                          children: playlists.map((pl) {
                            final isFav = pl.name == 'Favorites';
                            final isOpen = widget.activePlaylistId == pl.id;
                            return _SidebarCompactRow(
                              icon: isFav
                                  ? Icons.favorite_rounded
                                  : Icons.queue_music_rounded,
                              iconColor: isOpen
                                  ? p.accent
                                  : (isFav
                                      ? OasisPalette.favorite
                                      : p.textTertiary),
                              label: pl.name,
                              highlighted: isOpen,
                              trailing: '${pl.trackIds.length}',
                              onTap: () => PlaylistScreen.open(context, pl),
                            );
                          }).toList(),
                        ),
                ),
                const SizedBox(height: 12),

                // --- ARTISTS ---
                _SidebarSectionHeader(
                  label: 'ARTISTS',
                  count: artists.length,
                  expanded: _artistsOpen,
                  onToggle: () => setState(() => _artistsOpen = !_artistsOpen),
                  onOpenTab: () => widget.onOpenLibrarySection(1),
                ),
                AnimatedSize(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !_artistsOpen
                      ? const SizedBox.shrink()
                      : artists.isEmpty
                          ? _SidebarEmptyHint(
                              text: 'No saved artists',
                              onTap: () => widget.onOpenLibrarySection(1),
                            )
                          : Column(
                              children: artists.map((a) {
                                return _SidebarCompactRow(
                                  icon: Icons.person_rounded,
                                  iconColor: p.accent,
                                  label: a.title,
                                  onTap: () {
                                    ArtistSheet.show(
                                      context,
                                      artistName: a.title,
                                      coverUrl: a.coverUrl,
                                      fallbackTracks: a.sampleTracks,
                                    );
                                  },
                                );
                              }).toList(),
                            ),
                ),
                const SizedBox(height: 12),

                // --- ALBUMS ---
                _SidebarSectionHeader(
                  label: 'ALBUMS',
                  count: albums.length,
                  expanded: _albumsOpen,
                  onToggle: () => setState(() => _albumsOpen = !_albumsOpen),
                  onOpenTab: () => widget.onOpenLibrarySection(2),
                ),
                AnimatedSize(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !_albumsOpen
                      ? const SizedBox.shrink()
                      : albums.isEmpty
                          ? _SidebarEmptyHint(
                              text: 'No saved albums',
                              onTap: () => widget.onOpenLibrarySection(2),
                            )
                          : Column(
                              children: albums.map((al) {
                                return _SidebarCompactRow(
                                  icon: Icons.album_rounded,
                                  iconColor: p.accent,
                                  label: al.title,
                                  onTap: () {
                                    if (al.identifier != null &&
                                        al.identifier!.isNotEmpty) {
                                      widget.onOpenItemTracks(
                                        Track(
                                          id: al.identifier!,
                                          identifier: al.identifier,
                                          title: al.title,
                                          artist: al.subtitle,
                                          album: al.title,
                                          albumCover: al.coverUrl,
                                          duration: 0,
                                          genre: '',
                                          releaseDate: '',
                                        ),
                                      );
                                    } else if (al.sampleTracks.isNotEmpty) {
                                      player.play(
                                        al.sampleTracks.first,
                                        playlist: al.sampleTracks,
                                      );
                                    } else {
                                      widget.onOpenLibrarySection(2);
                                    }
                                  },
                                );
                              }).toList(),
                            ),
                ),
                const SizedBox(height: 12),

                // --- UPLOADS ---
                _SidebarSectionHeader(
                  label: 'UPLOADS',
                  count: uploads.length,
                  expanded: _uploadsOpen,
                  onToggle: () => setState(() => _uploadsOpen = !_uploadsOpen),
                  onOpenTab: () => widget.onOpenLibrarySection(3),
                  trailing: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => widget.onOpenLibrarySection(3),
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.upload_file_rounded,
                        size: 16,
                        color: p.textSecondary,
                      ),
                    ),
                  ),
                ),
                AnimatedSize(
                  duration: reducedMotion
                      ? Duration.zero
                      : const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: !_uploadsOpen
                      ? const SizedBox.shrink()
                      : uploads.isEmpty
                          ? _SidebarEmptyHint(
                              text: 'Upload your tracks',
                              onTap: () => widget.onOpenLibrarySection(3),
                            )
                          : Column(
                              children: uploads.map((t) {
                                final isCur = player.currentTrack?.id == t.id;
                                return _SidebarCompactRow(
                                  icon: isCur
                                      ? Icons.graphic_eq_rounded
                                      : Icons.audio_file_rounded,
                                  iconColor: isCur ? p.accent : p.textTertiary,
                                  label: t.title,
                                  highlighted: isCur,
                                  onTap: () => player.play(t, playlist: uploads),
                                );
                              }).toList(),
                            ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(OasisRadii.md),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ThemeSelectionScreen()),
              ),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(OasisRadii.md),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: p.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        widget.themeName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: p.textPrimary,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.palette_outlined,
                      size: 16,
                      color: p.textTertiary,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showQuickCreate(BuildContext context) {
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
}

class _SidebarNavTile extends StatelessWidget {
  final _NavItem item;
  final bool selected;
  final VoidCallback onTap;

  const _SidebarNavTile({
    required this.item,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final duration =
        reducedMotion ? Duration.zero : const Duration(milliseconds: 220);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OasisRadii.md),
        hoverColor: p.accent.withValues(alpha: 0.08),
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(OasisRadii.md),
            color: selected
                ? p.accent.withValues(alpha: p.isDark ? 0.22 : 0.16)
                : Colors.transparent,
          ),
          child: Row(
            children: [
              AnimatedScale(
                scale: selected && !reducedMotion ? 1.08 : 1.0,
                duration: duration,
                curve: Curves.easeOutBack,
                child: Icon(
                  selected ? item.activeIcon : item.icon,
                  color: selected ? p.accent : p.textSecondary,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              AnimatedDefaultTextStyle(
                duration: duration,
                style: TextStyle(
                  color: selected ? p.textPrimary : p.textSecondary,
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
                child: Text(item.label),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NowPlayingRail extends StatelessWidget {
  final VoidCallback? onClose;

  const _NowPlayingRail({this.onClose});

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();
    final current = player.currentTrack;
    final queue = player.currentQueue;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      width: 304,
      decoration: BoxDecoration(
        color: p.rail,
        border: Border(left: BorderSide(color: p.border)),
      ),
      padding: const EdgeInsets.fromLTRB(18, 16, 14, 12),
      child: current == null
          ? Column(
              children: [
                Row(
                  children: [
                    Text(
                      'QUEUE',
                      style: OasisText.eyebrow.copyWith(color: p.textTertiary),
                    ),
                    const Spacer(),
                    if (onClose != null)
                      IconButton(
                        tooltip: 'Close panel',
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: p.textTertiary,
                        ),
                        onPressed: onClose,
                      ),
                  ],
                ),
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.headphones_rounded,
                          size: 40,
                          color: p.accent.withValues(alpha: 0.45),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Nothing playing',
                          style: TextStyle(
                            color: p.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Pick a mood or track to fill your queue.',
                          textAlign: TextAlign.center,
                          style:
                              OasisText.caption.copyWith(color: p.textTertiary),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'NOW PLAYING',
                      style: OasisText.eyebrow.copyWith(color: p.textTertiary),
                    ),
                    const Spacer(),
                    if (onClose != null)
                      IconButton(
                        tooltip: 'Close panel',
                        constraints: const BoxConstraints(
                          minWidth: 32,
                          minHeight: 32,
                        ),
                        padding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          Icons.close_rounded,
                          size: 18,
                          color: p.textTertiary,
                        ),
                        onPressed: onClose,
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    FullScreenPlayer.route(),
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(OasisRadii.lg),
                      boxShadow: [
                        BoxShadow(
                          color: p.shadow,
                          blurRadius: 18,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: AnimatedSwitcher(
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 280),
                      child: OasisArtwork(
                        key: ValueKey('rail_art_${current.id}'),
                        url: current.albumCover,
                        size: 268,
                        radius: OasisRadii.lg,
                        fallbackColor: p.accent,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            current.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: p.textPrimary,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            current.artist,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: OasisText.subtitle
                                .copyWith(color: p.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    AnimatedFavoriteButton(
                      isFavorite: player.isFavorite(current),
                      onPressed: () => player.toggleFavorite(current),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Divider(color: p.border, height: 1),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'UP NEXT · ${queue.length}',
                      style: OasisText.eyebrow.copyWith(color: p.textTertiary),
                    ),
                    if (queue.length > 1)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: player.clearQueue,
                        child: Text(
                          'Clear',
                          style: TextStyle(
                            color: p.textTertiary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: ReorderableListView.builder(
                    itemCount: queue.length,
                    onReorder: player.moveQueueItem,
                    itemBuilder: (_, i) {
                      final t = queue[i];
                      final isCur = t.id == current.id;
                      return Material(
                        key: ValueKey('rail_q_${t.id}_$i'),
                        color: Colors.transparent,
                        child: TrackTile(
                          track: t,
                          isCurrent: isCur,
                          isPlaying: isCur && player.isPlaying,
                          onTap: () => player.play(t, playlist: queue),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Remove from queue',
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.close_rounded,
                                  color: p.textTertiary,
                                  size: 16,
                                ),
                                onPressed: () => player.removeFromQueue(i),
                              ),
                              ReorderableDragStartListener(
                                index: i,
                                child: Padding(
                                  padding: const EdgeInsets.all(4),
                                  child: Icon(
                                    Icons.drag_handle_rounded,
                                    color: p.textTertiary,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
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

class _DesktopTransportBar extends StatelessWidget {
  final bool showQueueToggle;
  final bool queueOpen;
  final VoidCallback onToggleQueue;

  const _DesktopTransportBar({
    required this.showQueueToggle,
    required this.queueOpen,
    required this.onToggleQueue,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();
    final track = player.currentTrack;
    if (track == null) return const SizedBox.shrink();

    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
        child: Container(
          height: 84,
          padding: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: p.transportBar.withValues(alpha: p.isDark ? 0.62 : 0.68),
            border: Border(
              top: BorderSide(
                color: p.isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : Colors.black.withValues(alpha: 0.06),
                width: 1,
              ),
            ),
          ),
          child: Row(
        children: [
          SizedBox(
            width: 280,
            child: Row(
              children: [
                GestureDetector(
                  onTap: () => Navigator.of(context).push(
                    FullScreenPlayer.route(),
                  ),
                  child: OasisArtwork(
                    url: track.albumCover,
                    size: 52,
                    radius: OasisRadii.sm,
                    fallbackColor: p.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: OasisText.body.copyWith(color: p.textPrimary),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        player.lastError ?? track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: player.lastError != null
                              ? OasisPalette.danger
                              : p.textSecondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                AnimatedFavoriteButton(
                  isFavorite: player.isFavorite(track),
                  onPressed: () => player.toggleFavorite(track),
                  size: 20,
                ),
              ],
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'Shuffle',
                          iconSize: 19,
                          icon: Icon(
                            Icons.shuffle_rounded,
                            color: player.isShuffle ? p.accent : p.textTertiary,
                          ),
                          onPressed: player.toggleShuffle,
                        ),
                        IconButton(
                          tooltip: 'Previous',
                          iconSize: 24,
                          icon: Icon(
                            Icons.skip_previous_rounded,
                            color: p.textPrimary,
                          ),
                          onPressed: player.playPrevious,
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 40,
                          height: 40,
                          child: player.isBuffering
                              ? Padding(
                                  padding: const EdgeInsets.all(9),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: p.accent,
                                  ),
                                )
                              : FilledButton(
                                  style: FilledButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    backgroundColor: p.accent,
                                    foregroundColor: p.onAccent,
                                    shape: const CircleBorder(),
                                  ),
                                  onPressed: () => player.isPlaying
                                      ? player.pause()
                                      : player.resume(),
                                  child: Icon(
                                    player.isPlaying
                                        ? Icons.pause_rounded
                                        : Icons.play_arrow_rounded,
                                    size: 23,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Next',
                          iconSize: 24,
                          icon: Icon(
                            Icons.skip_next_rounded,
                            color: p.textPrimary,
                          ),
                          onPressed: () => player.playNext(),
                        ),
                        IconButton(
                          tooltip: 'Repeat',
                          iconSize: 19,
                          icon: Icon(
                            player.loopMode == LoopMode.one
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded,
                            color: player.loopMode == LoopMode.off
                                ? p.textTertiary
                                : p.accent,
                          ),
                          onPressed: player.cycleLoopMode,
                        ),
                      ],
                    ),
                    StreamBuilder<Duration>(
                      stream: player.positionStream,
                      initialData: player.currentPosition,
                      builder: (context, posSnap) {
                        return StreamBuilder<Duration>(
                          stream: player.durationStream,
                          initialData: player.totalDuration,
                          builder: (context, durSnap) {
                            final pos = posSnap.data ?? Duration.zero;
                            final dur = durSnap.data ?? Duration.zero;
                            final max = dur.inMilliseconds > 0
                                ? dur.inMilliseconds.toDouble()
                                : 1.0;
                            final val = pos.inMilliseconds
                                .clamp(0, max.toInt())
                                .toDouble();
                            String fmt(Duration d) {
                              final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
                              final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
                              return d.inHours > 0 ? '${d.inHours}:$m:$s' : '$m:$s';
                            }
                            return Row(
                              children: [
                                SizedBox(
                                  width: 40,
                                  child: Text(
                                    fmt(pos),
                                    textAlign: TextAlign.right,
                                    style: OasisText.caption.copyWith(
                                      color: p.textTertiary,
                                      fontSize: 11,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: SliderTheme(
                                    data: SliderTheme.of(context).copyWith(
                                      trackHeight: 3.5,
                                      thumbShape: const RoundSliderThumbShape(
                                        enabledThumbRadius: 5,
                                      ),
                                      overlayShape:
                                          const RoundSliderOverlayShape(
                                        overlayRadius: 10,
                                      ),
                                      activeTrackColor: p.accent,
                                      inactiveTrackColor: p.border,
                                      thumbColor: p.accent,
                                    ),
                                    child: SizedBox(
                                      height: 18,
                                      child: Slider(
                                        min: 0,
                                        max: max,
                                        value: val,
                                        onChanged: (v) => player.seek(
                                          Duration(milliseconds: v.round()),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                SizedBox(
                                  width: 40,
                                  child: Text(
                                    fmt(dur),
                                    style: OasisText.caption.copyWith(
                                      color: p.textTertiary,
                                      fontSize: 11,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 220,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (showQueueToggle)
                  IconButton(
                    tooltip: 'Toggle queue panel',
                    icon: Icon(
                      Icons.queue_music_rounded,
                      color: queueOpen ? p.accent : p.textSecondary,
                      size: 21,
                    ),
                    onPressed: onToggleQueue,
                  ),
                const SizedBox(width: 52),
                IconButton(
                  tooltip: 'Open full player',
                  icon: Icon(
                    Icons.open_in_full_rounded,
                    color: p.textSecondary,
                    size: 19,
                  ),
                  onPressed: () => Navigator.of(context).push(
                    FullScreenPlayer.route(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
      ),
    );
  }
}

class _FloatingBottomNav extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  const _FloatingBottomNav({
    required this.selectedIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return ClipRRect(
      borderRadius: BorderRadius.circular(OasisRadii.xl),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          height: 62,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: p.surface.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(OasisRadii.xl),
            border: Border.all(color: p.border),
            boxShadow: [
              BoxShadow(
                color: p.shadow,
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: List.generate(_navItems.length, (i) {
              final item = _navItems[i];
              final selected = i == selectedIndex;
              return Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(OasisRadii.lg),
                    onTap: () => onSelect(i),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          selected ? item.activeIcon : item.icon,
                          color: selected ? p.accent : p.textTertiary,
                          size: 22,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          item.label,
                          style: TextStyle(
                            color: selected ? p.textPrimary : p.textTertiary,
                            fontSize: 11,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          ),
        ),
      ),
    );
  }
}
class _SidebarSectionHeader extends StatelessWidget {
  final String label;
  final int count;
  final bool expanded;
  final VoidCallback onToggle;
  final VoidCallback onOpenTab;
  final Widget? trailing;

  const _SidebarSectionHeader({
    required this.label,
    required this.count,
    required this.expanded,
    required this.onToggle,
    required this.onOpenTab,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(6),
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.all(2),
              child: AnimatedRotation(
                turns: expanded ? 0.25 : 0.0,
                duration: reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: p.textTertiary,
                ),
              ),
            ),
          ),
          const SizedBox(width: 2),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: onOpenTab,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                child: Row(
                  children: [
                    Text(
                      label,
                      style: OasisText.eyebrow.copyWith(color: p.textTertiary),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '$count',
                      style: OasisText.caption.copyWith(
                        color: p.textTertiary.withValues(alpha: 0.7),
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (trailing != null) trailing!,
        ],
      ),
    );
  }
}

class _SidebarCompactRow extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String? trailing;
  final bool highlighted;
  final VoidCallback onTap;

  const _SidebarCompactRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    this.trailing,
    this.highlighted = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Material(
      color: highlighted ? p.accent.withValues(alpha: 0.12) : Colors.transparent,
      borderRadius: BorderRadius.circular(OasisRadii.sm),
      child: InkWell(
        borderRadius: BorderRadius.circular(OasisRadii.sm),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6.5),
          child: Row(
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: highlighted ? p.accent : p.textSecondary,
                    fontSize: 13,
                    fontWeight: highlighted ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (trailing != null)
                Text(
                  trailing!,
                  style: OasisText.caption
                      .copyWith(color: p.textTertiary, fontSize: 11),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SidebarEmptyHint extends StatelessWidget {
  final String text;
  final VoidCallback onTap;

  const _SidebarEmptyHint({required this.text, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return InkWell(
      borderRadius: BorderRadius.circular(OasisRadii.sm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 6),
        child: Text(
          text,
          style: OasisText.caption.copyWith(
            color: p.textTertiary,
            fontStyle: FontStyle.italic,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}
