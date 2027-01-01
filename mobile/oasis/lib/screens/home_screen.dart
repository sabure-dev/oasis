import 'package:flutter/material.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/auth_provider.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/screens/playlist_screen.dart';
import 'package:oasis/screens/theme_selection_screen.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/glass_card.dart';
import 'package:oasis/widgets/playlist_card.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:provider/provider.dart';

class HomeScreen extends StatefulWidget {
  final ValueChanged<int>? onNavigateTab;
  final ValueChanged<Track>? onOpenItemTracks;

  const HomeScreen({
    super.key,
    this.onNavigateTab,
    this.onOpenItemTracks,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ApiService _apiService = ApiService.instance;
  final Map<String, List<Track>> _moodCache = {};
  int _selectedMoodIndex = 0;
  bool _loadingMood = false;
  String? _moodError;

  OasisMood get _activeMood => oasisMoods[_selectedMoodIndex];
  List<Track> get _activeTracks => _moodCache[_activeMood.query] ?? const [];

  @override
  void initState() {
    super.initState();
    final cached = context.read<PlayerProvider>().store.getAllCachedMoodTracks();
    if (cached.isNotEmpty) {
      _moodCache.addAll(cached);
    }
    _loadMood(_selectedMoodIndex);
  }

  Future<void> _loadMood(int index, {bool forceRefresh = false}) async {
    final mood = oasisMoods[index];
    if (!forceRefresh && _moodCache.containsKey(mood.query)) {
      setState(() => _moodError = null);
      return;
    }
    setState(() {
      _loadingMood = true;
      _moodError = null;
    });
    try {
      final results = await _apiService.search(
        mood.query,
        limit: 16,
        musicOnly: true,
        sort: 'downloads desc',
      );
      if (!mounted) return;
      context
          .read<PlayerProvider>()
          .store
          .setCachedMoodTracks(mood.query, results);
      setState(() {
        _moodCache[mood.query] = results;
        _loadingMood = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _moodError = e.toString().replaceFirst('Exception: ', '');
        _loadingMood = false;
      });
    }
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 6) return 'Good night';
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();
    final user = context.watch<AuthProvider>().currentUser;
    final playlists = player.playlists;
    final recent = player.recentTracks;
    final mostPlayed = player.mostPlayedTracks;
    final isWide = MediaQuery.sizeOf(context).width >= 720;
    final hPad = isWide ? 32.0 : 18.0;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final tracks = _activeTracks;
    final quickPicks = tracks.take(8).toList();
    final featuredAlbums =
        tracks.length > 4 ? tracks.skip(2).take(10).toList() : tracks;

    // Theme-adaptive hero wash — stays harmonious with every preset palette
    final adaptiveAccent = _activeMood.label == 'All'
        ? p.accent
        : Color.lerp(p.accent, _activeMood.tint, 0.28)!;
    final washColor = Color.lerp(
      p.background,
      adaptiveAccent,
      p.isDark ? 0.18 : 0.12,
    )!;

    return Scaffold(
      backgroundColor: p.background,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 420,
            child: IgnorePointer(
              child: AnimatedContainer(
                duration: reducedMotion
                    ? Duration.zero
                    : const Duration(milliseconds: 460),
                curve: Curves.easeOutCubic,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      washColor,
                      washColor.withValues(alpha: 0.55),
                      washColor.withValues(alpha: 0.16),
                      washColor.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.38, 0.72, 1.0],
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    hPad,
                    isWide ? 42 : 18,
                    hPad,
                    14,
                  ),
                  sliver: SliverToBoxAdapter(
                    child: Builder(
                      builder: (context) {
                        final isOffline =
                            context.watch<AuthProvider>().isOffline ||
                                player.backendOffline;
                        final offlinePill = isOffline
                            ? Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: p.surface.withValues(alpha: 0.72),
                                  borderRadius:
                                      BorderRadius.circular(OasisRadii.pill),
                                  border: Border.all(color: p.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.wifi_off_rounded,
                                      size: 12,
                                      color: p.textSecondary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Offline',
                                      style: TextStyle(
                                        color: p.textSecondary,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : null;

                        final surpriseBtn = (recent.isNotEmpty ||
                                playlists.isNotEmpty ||
                                tracks.isNotEmpty)
                            ? IconButton(
                                tooltip: 'Surprise me',
                                constraints: isWide
                                    ? null
                                    : const BoxConstraints(
                                        minWidth: 36,
                                        minHeight: 36,
                                      ),
                                padding: isWide
                                    ? null
                                    : const EdgeInsets.all(6),
                                visualDensity: isWide
                                    ? null
                                    : VisualDensity.compact,
                                icon: Icon(
                                  Icons.casino_outlined,
                                  color: p.accent,
                                  size: isWide ? 24 : 21,
                                ),
                                onPressed: () {
                                  final seen = <String>{};
                                  final personal = <Track>[];
                                  for (final pl in playlists) {
                                    for (final t
                                        in player.getTracksForPlaylist(pl)) {
                                      if (seen.add(t.id)) personal.add(t);
                                    }
                                  }
                                  for (final t in recent) {
                                    if (seen.add(t.id)) personal.add(t);
                                  }
                                  final pool =
                                      personal.isNotEmpty ? personal : tracks;
                                  if (pool.isEmpty) return;
                                  final shuffled = List<Track>.from(pool)
                                    ..shuffle();
                                  player.play(
                                    shuffled.first,
                                    playlist: shuffled,
                                  );
                                },
                              )
                            : null;

                        final searchBtn = IconButton(
                          tooltip: 'Search',
                          constraints: isWide
                              ? null
                              : const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                          padding: isWide ? null : const EdgeInsets.all(6),
                          visualDensity:
                              isWide ? null : VisualDensity.compact,
                          icon: Icon(
                            Icons.search_rounded,
                            color: p.textPrimary,
                            size: isWide ? 24 : 22,
                          ),
                          onPressed: () => widget.onNavigateTab?.call(1),
                        );

                        final themeBtn = !isWide
                            ? IconButton(
                                tooltip: 'Appearance',
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                                padding: const EdgeInsets.all(6),
                                visualDensity: VisualDensity.compact,
                                icon: Icon(
                                  Icons.palette_outlined,
                                  color: p.textPrimary,
                                  size: 21,
                                ),
                                onPressed: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) =>
                                        const ThemeSelectionScreen(),
                                  ),
                                ),
                              )
                            : null;

                        if (!isWide) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  OasisLogoMark(size: 26, accent: p.accent),
                                  const SizedBox(width: 9),
                                  Text(
                                    'oasis',
                                    style: OasisText.brand.copyWith(
                                      color: p.textPrimary,
                                      fontSize: 16.5,
                                    ),
                                  ),
                                  const Spacer(),
                                  if (surpriseBtn != null) surpriseBtn,
                                  searchBtn,
                                  if (themeBtn != null) themeBtn,
                                ],
                              ),
                              const SizedBox(height: 14),
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      _greeting(),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: OasisText.pageTitle.copyWith(
                                        color: p.textPrimary,
                                        fontSize: 28,
                                      ),
                                    ),
                                  ),
                                  if (offlinePill != null) ...[
                                    const SizedBox(width: 8),
                                    offlinePill,
                                  ],
                                ],
                              ),
                              if (user != null) ...[
                                const SizedBox(height: 2),
                                Text(
                                  user.username,
                                  style: OasisText.subtitle
                                      .copyWith(color: p.textSecondary),
                                ),
                              ],
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Flexible(
                                        child: Text(
                                          _greeting(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: OasisText.pageTitle.copyWith(
                                            color: p.textPrimary,
                                            fontSize: 36,
                                          ),
                                        ),
                                      ),
                                      if (offlinePill != null) ...[
                                        const SizedBox(width: 10),
                                        offlinePill,
                                      ],
                                    ],
                                  ),
                                  if (user != null) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      user.username,
                                      style: OasisText.subtitle
                                          .copyWith(color: p.textSecondary),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            if (surpriseBtn != null) surpriseBtn,
                            searchBtn,
                          ],
                        );
                      },
                    ),
                  ),
                ),
                if (playlists.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 12, hPad, 12),
                    sliver: SliverToBoxAdapter(
                      child: OasisSectionHeader(
                        eyebrow: 'Your library',
                        title: 'Your playlists',
                        trailing: TextButton(
                          onPressed: () => widget.onNavigateTab?.call(2),
                          child: Text(
                            'See all',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 214,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: EdgeInsets.symmetric(horizontal: hPad - 6),
                        itemCount: playlists.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 6),
                        itemBuilder: (context, index) {
                          final playlist = playlists[index];
                          return StaggeredReveal(
                            index: index,
                            child: PlaylistCard(
                              playlist: playlist,
                              onTap: () =>
                                  PlaylistScreen.open(context, playlist),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
                if (recent.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      hPad,
                      playlists.isNotEmpty ? 24 : 12,
                      hPad,
                      10,
                    ),
                    sliver: SliverToBoxAdapter(
                      child: OasisSectionHeader(
                        eyebrow: 'Jump back in',
                        title: 'Recently played',
                        trailing: TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: p.textSecondary,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            visualDensity: VisualDensity.compact,
                            shape: RoundedRectangleBorder(
                              borderRadius:
                                  BorderRadius.circular(OasisRadii.pill),
                            ),
                          ),
                          icon: const Icon(
                            Icons.delete_sweep_outlined,
                            size: 17,
                          ),
                          label: const Text(
                            'Clear',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onPressed: () {
                            final snapshot = List<Track>.from(recent);
                            final messenger = ScaffoldMessenger.of(context);
                            player.clearHistory();
                            messenger
                              ..clearSnackBars()
                              ..showSnackBar(
                                SnackBar(
                                  content:
                                      const Text('Cleared listening history'),
                                  action: SnackBarAction(
                                    label: 'Undo',
                                    onPressed: () =>
                                        player.restoreRecent(snapshot),
                                  ),
                                ),
                              );
                          },
                        ),
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: EdgeInsets.symmetric(horizontal: hPad - 10),
                    sliver: SliverList.builder(
                      itemCount: recent.take(8).length,
                      itemBuilder: (context, index) {
                        final track = recent[index];
                        final isCurrent = player.currentTrack?.id == track.id;
                        return AnimatedRemovableItem(
                          key: ValueKey('recent_${track.id}'),
                          onRemove: () {
                            final snapshot = List<Track>.from(recent);
                            final messenger = ScaffoldMessenger.of(context);
                            player.removeFromRecent(track);
                            messenger
                              ..clearSnackBars()
                              ..showSnackBar(
                                SnackBar(
                                  content: Text(
                                    'Removed "${track.title}" from history',
                                  ),
                                  action: SnackBarAction(
                                    label: 'Undo',
                                    onPressed: () =>
                                        player.restoreRecent(snapshot),
                                  ),
                                ),
                              );
                          },
                          builder: (context, triggerRemove) => TrackTile(
                            track: track,
                            isCurrent: isCurrent,
                            isPlaying: isCurrent && player.isPlaying,
                            onTap: () => player.play(track, playlist: recent),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                IconButton(
                                  tooltip: 'Play next',
                                  icon: Icon(
                                    Icons.playlist_play_rounded,
                                    color: p.textTertiary,
                                    size: 20,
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
                                IconButton(
                                  tooltip: 'Remove from history',
                                  icon: Icon(
                                    Icons.close_rounded,
                                    color: p.textTertiary,
                                    size: 18,
                                  ),
                                  onPressed: triggerRemove,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
                if (mostPlayed.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 26, hPad, 12),
                    sliver: SliverToBoxAdapter(
                      child: OasisSectionHeader(
                        eyebrow: 'On repeat',
                        title: 'Most played',
                        trailing: TextButton(
                          onPressed: () => PlaylistScreen.open(
                            context,
                            player.mostPlayedPlaylist,
                          ),
                          child: Text(
                            'See all',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 186,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: EdgeInsets.symmetric(horizontal: hPad),
                        itemCount: mostPlayed.take(10).length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final track = mostPlayed[index];
                          final count = player.store.getPlayCount(track.id);
                          return GestureDetector(
                            onTap: () =>
                                player.play(track, playlist: mostPlayed),
                            child: SizedBox(
                              width: 128,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Stack(
                                    children: [
                                      OasisArtwork(
                                        url: track.albumCover,
                                        size: 128,
                                        radius: OasisRadii.md,
                                        fallbackColor: p.accent,
                                      ),
                                      if (count > 0)
                                        Positioned(
                                          right: 6,
                                          bottom: 6,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: Colors.black
                                                  .withValues(alpha: 0.68),
                                              borderRadius:
                                                  BorderRadius.circular(99),
                                            ),
                                            child: Text(
                                              '×$count',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 7),
                                  Text(
                                    track.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: p.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    track.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: OasisText.caption
                                        .copyWith(color: p.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
                // Recommendations below personal library
                if (playlists.isNotEmpty ||
                    recent.isNotEmpty ||
                    mostPlayed.isNotEmpty)
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 30, hPad, 12),
                    sliver: const SliverToBoxAdapter(
                      child: OasisSectionHeader(
                        eyebrow: 'More to explore',
                        title: 'Discover',
                      ),
                    ),
                  ),
                // Cozy pastel mood chips (filter recommendations below)
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 40,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.symmetric(horizontal: hPad),
                      itemCount: oasisMoods.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final mood = oasisMoods[index];
                        final selected = index == _selectedMoodIndex;
                        return GestureDetector(
                          onTap: () {
                            if (_selectedMoodIndex == index) return;
                            setState(() => _selectedMoodIndex = index);
                            _loadMood(index);
                          },
                          child: AnimatedContainer(
                            duration: reducedMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 8,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected ? p.accent : p.surface,
                              borderRadius:
                                  BorderRadius.circular(OasisRadii.pill),
                              border: Border.all(
                                color: selected ? p.accent : p.border,
                              ),
                              boxShadow: selected
                                  ? [
                                      BoxShadow(
                                        color: p.accent.withValues(alpha: 0.28),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Text(
                              mood.label,
                              style: TextStyle(
                                color: selected ? p.onAccent : p.textPrimary,
                                fontSize: 13.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                // Quick picks
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(hPad, 22, hPad, 14),
                  sliver: SliverToBoxAdapter(
                    child: OasisSectionHeader(
                      eyebrow: 'Internet Archive · ${_activeMood.label}',
                      title: 'Quick picks',
                      trailing: quickPicks.isNotEmpty
                          ? OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: p.textPrimary,
                                backgroundColor: p.surface,
                                side: BorderSide(color: p.border),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius:
                                      BorderRadius.circular(OasisRadii.pill),
                                ),
                              ),
                              onPressed: () => player.play(
                                quickPicks.first,
                                playlist: quickPicks,
                              ),
                              child: const Text(
                                'Play all',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            )
                          : null,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: _loadingMood && quickPicks.isEmpty
                      ? const SizedBox(
                          height: 220,
                          child: Center(child: CircularProgressIndicator()),
                        )
                      : _moodError != null && quickPicks.isEmpty
                          ? Padding(
                              padding: EdgeInsets.symmetric(horizontal: hPad),
                              child: GlassCard(
                                borderRadius: OasisRadii.lg,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 14,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.wifi_off_rounded,
                                      size: 20,
                                      color: p.textSecondary,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Offline mode',
                                            style: OasisText.body.copyWith(
                                              color: p.textPrimary,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Your playlists, history, and saved music stay available above.',
                                            style: OasisText.caption.copyWith(
                                              color: p.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => _loadMood(
                                        _selectedMoodIndex,
                                        forceRefresh: true,
                                      ),
                                      child: const Text('Retry'),
                                    ),
                                  ],
                                ),
                              ),
                            )
                          : _QuickPicksGrid(
                              tracks: quickPicks,
                              isWide: isWide,
                              hPad: hPad,
                              onOpenTracklist: widget.onOpenItemTracks,
                            ),
                ),
                if (featuredAlbums.isNotEmpty) ...[
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(hPad, 30, hPad, 14),
                    sliver: SliverToBoxAdapter(
                      child: OasisSectionHeader(
                        eyebrow: 'Internet Archive',
                        title: 'Featured releases',
                        trailing: TextButton(
                          onPressed: () => widget.onNavigateTab?.call(1),
                          child: Text(
                            'Explore all',
                            style: TextStyle(
                              color: p.accent,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: CoverFlowCarousel(
                      height: 248,
                      viewportFraction: isWide ? 0.27 : 0.56,
                      initialIndex: 2,
                      itemCount: featuredAlbums.length,
                      itemBuilder: (context, index, isFocused) {
                        final item = featuredAlbums[index];
                        return _SquareAlbumCard(
                          track: item,
                          onTap: () {
                            if (widget.onOpenItemTracks != null) {
                              widget.onOpenItemTracks!(item);
                            } else {
                              player.play(item, playlist: featuredAlbums);
                            }
                          },
                          onQuickPlay: () =>
                              player.play(item, playlist: featuredAlbums),
                        );
                      },
                    ),
                  ),
                ],
                const SliverToBoxAdapter(child: SizedBox(height: 150)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickPicksGrid extends StatelessWidget {
  final List<Track> tracks;
  final bool isWide;
  final double hPad;
  final ValueChanged<Track>? onOpenTracklist;

  const _QuickPicksGrid({
    required this.tracks,
    required this.isWide,
    required this.hPad,
    this.onOpenTracklist,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();
    if (tracks.isEmpty) return const SizedBox.shrink();

    if (isWide) {
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: hPad - 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final cols = constraints.maxWidth >= 680 ? 2 : 1;
            const spacing = 12.0;
            final itemWidth =
                (constraints.maxWidth - (cols - 1) * spacing) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: 2,
              children: tracks.map((track) {
                final isCurrent = player.currentTrack?.id == track.id;
                return SizedBox(
                  width: itemWidth,
                  child: TrackTile(
                    track: track,
                    isCurrent: isCurrent,
                    isPlaying: isCurrent && player.isPlaying,
                    subtitle: track.downloads > 0
                        ? '${track.artist} · ↓ ${track.downloads}'
                        : track.artist,
                    onTap: () => player.play(track, playlist: tracks),
                    trailing: onOpenTracklist != null
                        ? IconButton(
                            tooltip: 'Open tracklist',
                            icon: Icon(
                              Icons.more_vert_rounded,
                              color: p.textTertiary,
                              size: 19,
                            ),
                            onPressed: () => onOpenTracklist!(track),
                          )
                        : null,
                  ),
                );
              }).toList(),
            );
          },
        ),
      );
    }

    const perCol = 4;
    final colCount = (tracks.length / perCol).ceil();
    final colWidth = MediaQuery.sizeOf(context).width * 0.84;

    return SizedBox(
      height: 274,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: hPad - 8),
        itemCount: colCount,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, colIndex) {
          final slice = tracks.skip(colIndex * perCol).take(perCol).toList();
          return SizedBox(
            width: colWidth,
            child: Column(
              children: slice.map((track) {
                final isCurrent = player.currentTrack?.id == track.id;
                return TrackTile(
                  track: track,
                  isCurrent: isCurrent,
                  isPlaying: isCurrent && player.isPlaying,
                  onTap: () => player.play(track, playlist: tracks),
                );
              }).toList(),
            ),
          );
        },
      ),
    );
  }
}

class _SquareAlbumCard extends StatefulWidget {
  final Track track;
  final VoidCallback onTap;
  final VoidCallback onQuickPlay;

  const _SquareAlbumCard({
    required this.track,
    required this.onTap,
    required this.onQuickPlay,
  });

  @override
  State<_SquareAlbumCard> createState() => _SquareAlbumCardState();
}

class _SquareAlbumCardState extends State<_SquareAlbumCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox(
          width: 172,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(OasisRadii.md),
                  boxShadow: [
                    BoxShadow(
                      color: p.shadow,
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    OasisArtwork(
                      url: widget.track.albumCover,
                      size: 172,
                      radius: OasisRadii.md,
                    ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: _hovered ? 1.0 : 0.0,
                        child: Material(
                          color: p.accent,
                          shape: const CircleBorder(),
                          elevation: 4,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: widget.onQuickPlay,
                            child: SizedBox(
                              width: 40,
                              height: 40,
                              child: Icon(
                                Icons.play_arrow_rounded,
                                color: p.onAccent,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                widget.track.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: p.textPrimary,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  letterSpacing: -0.15,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.track.artist,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: OasisText.caption.copyWith(
                  color: p.textTertiary,
                  fontSize: 12.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
