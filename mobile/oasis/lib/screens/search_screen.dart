import 'package:flutter/material.dart';
import 'package:oasis/models/track.dart';
import 'package:oasis/providers/auth_provider.dart';
import 'package:oasis/providers/player_provider.dart';
import 'package:oasis/services/api_service.dart';
import 'package:oasis/theme/oasis_tokens.dart';
import 'package:oasis/widgets/album_sheet.dart';
import 'package:oasis/widgets/track_tile.dart';
import 'package:provider/provider.dart';

class _GenreItem {
  final String label;
  final IconData icon;
  final Color color;

  const _GenreItem(this.label, this.icon, this.color);
}

final List<_GenreItem> _genres = [
  _GenreItem('Jazz', Icons.music_note_rounded, meowdokuGenrePalette[0]),
  _GenreItem('Lofi', Icons.nightlight_round, meowdokuGenrePalette[1]),
  _GenreItem('Ambient', Icons.waves_rounded, meowdokuGenrePalette[2]),
  _GenreItem('Synthwave', Icons.blur_on_rounded, meowdokuGenrePalette[3]),
  _GenreItem('Rock', Icons.bolt_rounded, meowdokuGenrePalette[4]),
  _GenreItem('Classical', Icons.piano_rounded, meowdokuGenrePalette[5]),
  _GenreItem('Electronic', Icons.graphic_eq_rounded, meowdokuGenrePalette[6]),
  _GenreItem('Grateful Dead', Icons.album_rounded, meowdokuGenrePalette[7]),
];

class SearchScreen extends StatefulWidget {
  final ValueNotifier<String?>? externalQuery;

  const SearchScreen({super.key, this.externalQuery});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final ApiService _apiService = ApiService.instance;
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();

  List<Track> _searchResults = [];
  bool _isLoading = false;
  bool _isPaginating = false;
  bool _hasMore = true;
  bool _musicOnly = true;
  String _sort = 'downloads desc';
  int _offset = 0;
  String _currentQuery = '';
  String? _errorMessage;

  static const _pageSize = 20;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    widget.externalQuery?.addListener(_onExternalQuery);
  }

  void _onExternalQuery() {
    final q = widget.externalQuery?.value?.trim();
    if (q == null || q.isEmpty || !mounted) return;
    _searchController.text = q;
    _performSearch(q);
    widget.externalQuery?.value = null;
  }

  @override
  void dispose() {
    widget.externalQuery?.removeListener(_onExternalQuery);
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    if (pos.pixels >= pos.maxScrollExtent - 200 &&
        !_isPaginating &&
        !_isLoading &&
        _hasMore &&
        _currentQuery.isNotEmpty) {
      _performSearch(_currentQuery, paginate: true);
    }
  }

  Future<void> _performSearch(String query, {bool paginate = false}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchResults = [];
        _currentQuery = '';
        _offset = 0;
        _hasMore = true;
        _errorMessage = null;
      });
      return;
    }

    if (paginate) {
      setState(() => _isPaginating = true);
    } else {
      context.read<PlayerProvider>().addRecentSearch(trimmed);
      setState(() {
        _isLoading = true;
        _searchResults = [];
        _offset = 0;
        _hasMore = true;
        _currentQuery = trimmed;
        _errorMessage = null;
      });
    }

    final authProvider = context.read<AuthProvider>();
    try {
      await authProvider.performSafeCall(() async {
        final results = await _apiService.search(
          _currentQuery,
          offset: _offset,
          limit: _pageSize,
          musicOnly: _musicOnly,
          sort: _sort,
        );
        if (!mounted) return;
        setState(() {
          if (results.isNotEmpty) {
            _searchResults.addAll(results);
            _offset += results.length;
            _hasMore = results.length == _pageSize;
          } else {
            _hasMore = false;
          }
        });
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.toString().replaceFirst('Exception: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _isPaginating = false;
        });
      }
    }
  }

  Future<void> _openItemTracksSheet(Track item) async {
    final identifier = item.identifier ?? item.id;
    await AlbumTracklistSheet.show(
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
    final isWide = MediaQuery.sizeOf(context).width >= 720;
    final hPad = isWide ? 32.0 : 20.0;

    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        bottom: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(hPad, isWide ? 44 : 40, hPad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _searchController,
                onSubmitted: _performSearch,
                textInputAction: TextInputAction.search,
                style: TextStyle(color: p.textPrimary, fontSize: 15),
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: p.surface,
                  hintText: 'Search artists, albums, or concerts...',
                  hintStyle: TextStyle(color: p.textTertiary),
                  prefixIcon: Icon(Icons.search_rounded, color: p.textSecondary),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear search',
                          icon: Icon(
                            Icons.close_rounded,
                            color: p.textSecondary,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            _performSearch('');
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                    vertical: 14,
                    horizontal: 16,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OasisRadii.lg),
                    borderSide: BorderSide(color: p.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OasisRadii.lg),
                    borderSide: BorderSide(color: p.border),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(OasisRadii.lg),
                    borderSide: BorderSide(color: p.accent, width: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = constraints.maxWidth < 460;
                  final musicPill = _PillToggle(
                    label: 'Music only',
                    icon: Icons.music_note_rounded,
                    compact: compact,
                    selected: _musicOnly,
                    onTap: () {
                      setState(() => _musicOnly = !_musicOnly);
                      if (_currentQuery.isNotEmpty) {
                        _performSearch(_currentQuery);
                      }
                    },
                  );
                  final popPill = _PillToggle(
                    label: 'Popular',
                    compact: compact,
                    selected: _sort == 'downloads desc',
                    onTap: () => _setSort('downloads desc'),
                  );
                  final relPill = _PillToggle(
                    label: 'Relevant',
                    compact: compact,
                    selected: _sort == '',
                    onTap: () => _setSort(''),
                  );
                  final newPill = _PillToggle(
                    label: 'Newest',
                    compact: compact,
                    selected: _sort == 'date desc',
                    onTap: () => _setSort('date desc'),
                  );
                  if (compact) {
                    return Row(
                      children: [
                        Expanded(flex: 13, child: musicPill),
                        const SizedBox(width: 6),
                        Expanded(flex: 10, child: popPill),
                        const SizedBox(width: 6),
                        Expanded(flex: 10, child: relPill),
                        const SizedBox(width: 6),
                        Expanded(flex: 9, child: newPill),
                      ],
                    );
                  }
                  return Row(
                    children: [
                      musicPill,
                      const SizedBox(width: 8),
                      popPill,
                      const SizedBox(width: 8),
                      relPill,
                      const SizedBox(width: 8),
                      newPill,
                    ],
                  );
                },
              ),
              const SizedBox(height: 18),
              Expanded(
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _errorMessage != null
                        ? _buildErrorState()
                        : _searchResults.isEmpty && _currentQuery.isEmpty
                            ? _buildBrowseAll()
                            : _buildResultsList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _setSort(String value) {
    if (_sort == value) return;
    setState(() => _sort = value);
    if (_currentQuery.isNotEmpty) _performSearch(_currentQuery);
  }

  Widget _buildErrorState() {
    final p = context.oasis;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.cloud_off_rounded, color: p.textTertiary, size: 48),
          const SizedBox(height: 12),
          Text(
            _errorMessage ?? 'Search failed',
            textAlign: TextAlign.center,
            style: OasisText.subtitle.copyWith(color: p.textSecondary),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: () => _performSearch(_currentQuery),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsList() {
    final p = context.oasis;
    if (_searchResults.isEmpty) {
      return Center(
        child: Text(
          'No results found',
          style: OasisText.subtitle.copyWith(color: p.textSecondary),
        ),
      );
    }

    final width = MediaQuery.sizeOf(context).width;
    if (width >= 760) {
      final cols = width >= 1320 ? 5 : (width >= 1040 ? 4 : 3);
      return GridView.builder(
        controller: _scrollController,
        padding: const EdgeInsets.only(bottom: 140),
        itemCount: _searchResults.length + (_isPaginating ? 1 : 0),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: cols,
          crossAxisSpacing: 16,
          mainAxisSpacing: 20,
          childAspectRatio: 0.78,
        ),
        itemBuilder: (context, index) {
          if (index == _searchResults.length) {
            return const Center(child: CircularProgressIndicator());
          }
          final item = _searchResults[index];
          final player = context.watch<PlayerProvider>();
          final isCurrent = player.currentTrack?.id == item.id;
          return _ExploreAlbumGridCard(
            item: item,
            isCurrent: isCurrent,
            onTap: () => _openItemTracksSheet(item),
            onPlay: () async {
              await context.read<AuthProvider>().performSafeCall(() async {
                await player.play(item);
              });
            },
          );
        },
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.only(bottom: 160),
      itemCount: _searchResults.length + (_isPaginating ? 1 : 0),
      itemBuilder: (context, index) {
        if (index == _searchResults.length) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(14),
              child: CircularProgressIndicator(),
            ),
          );
        }

        final item = _searchResults[index];
        final player = context.watch<PlayerProvider>();
        final isCurrent = player.currentTrack?.id == item.id;
        final isSaved = player.isAlbumSaved(
          identifier: item.identifier ?? item.id,
          title: item.title,
          artist: item.artist,
        );

        final subParts = <String>[item.artist];
        if (item.releaseDate.isNotEmpty) subParts.add(item.releaseDate);
        if (item.downloads > 0) subParts.add('↓ ${item.downloads}');

        return TrackTile(
          track: item,
          isCurrent: isCurrent,
          isPlaying: isCurrent && player.isPlaying,
          subtitle: subParts.join(' · '),
          onTap: () => _openItemTracksSheet(item),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: isSaved ? 'Remove saved album' : 'Save album',
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: const EdgeInsets.all(6),
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  isSaved
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: isSaved ? p.accent : p.textTertiary,
                  size: 19,
                ),
                onPressed: () => player.toggleSaveAlbum(
                  title: item.title,
                  artist: item.artist,
                  coverUrl: item.albumCover,
                  identifier: item.identifier ?? item.id,
                ),
              ),
              IconButton(
                tooltip: 'Play first track',
                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                padding: const EdgeInsets.all(6),
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: p.surface,
                  foregroundColor: p.textPrimary,
                ),
                icon: const Icon(Icons.play_arrow_rounded, size: 19),
                onPressed: () async {
                  await context.read<AuthProvider>().performSafeCall(() async {
                    await player.play(item);
                  });
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBrowseAll() {
    final p = context.oasis;
    final player = context.watch<PlayerProvider>();
    final recent = player.recentSearches;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final crossAxisCount =
        screenWidth >= 1000 ? 4 : (screenWidth >= 600 ? 3 : 2);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (recent.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(
                child: OasisSectionHeader(title: 'Recent searches'),
              ),
              TextButton(
                onPressed: player.clearRecentSearches,
                child: Text(
                  'Clear',
                  style: TextStyle(color: p.textTertiary, fontSize: 12.5),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: recent.map((q) {
              return InputChip(
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                label: Text(
                  q,
                  style: TextStyle(
                    color: p.textPrimary,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                avatar: Icon(
                  Icons.history_rounded,
                  size: 15,
                  color: p.textTertiary,
                ),
                deleteIcon: Icon(
                  Icons.close_rounded,
                  size: 14,
                  color: p.textTertiary,
                ),
                backgroundColor: p.surface.withValues(
                  alpha: p.isDark ? 0.50 : 0.78,
                ),
                side: BorderSide.none,
                onPressed: () {
                  _searchController.text = q;
                  _performSearch(q);
                },
                onDeleted: () => player.removeRecentSearch(q),
              );
            }).toList(),
          ),
          const SizedBox(height: 22),
        ],
        const OasisSectionHeader(title: 'Browse Internet Archive'),
        const SizedBox(height: 14),
        Expanded(
          child: GridView.builder(
            padding: const EdgeInsets.only(bottom: 160),
            itemCount: _genres.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: 1.85,
            ),
            itemBuilder: (context, index) {
              final g = _genres[index];
              final end = Color.lerp(g.color, Colors.black, 0.14)!;
              return Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(OasisRadii.lg),
                  onTap: () {
                    _searchController.text = g.label;
                    _performSearch(g.label);
                  },
                  child: Ink(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(OasisRadii.lg),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [g.color, end],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: g.color.withValues(alpha: 0.28),
                          blurRadius: 12,
                          offset: const Offset(0, 5),
                        ),
                      ],
                    ),
                    child: Stack(
                      children: [
                        Positioned(
                          right: -10,
                          bottom: -10,
                          child: Icon(
                            g.icon,
                            size: 68,
                            color: Colors.white.withValues(alpha: 0.24),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Text(
                              g.label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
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
      ],
    );
  }
}

class _ExploreAlbumGridCard extends StatefulWidget {
  final Track item;
  final bool isCurrent;
  final VoidCallback onTap;
  final VoidCallback onPlay;

  const _ExploreAlbumGridCard({
    required this.item,
    required this.isCurrent,
    required this.onTap,
    required this.onPlay,
  });

  @override
  State<_ExploreAlbumGridCard> createState() => _ExploreAlbumGridCardState();
}

class _ExploreAlbumGridCardState extends State<_ExploreAlbumGridCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    final meta = [
      widget.item.artist,
      if (widget.item.releaseDate.isNotEmpty) widget.item.releaseDate,
    ].join(' · ');

    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Container(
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
                  fit: StackFit.expand,
                  children: [
                    OasisArtwork(
                      url: widget.item.albumCover,
                      size: 260,
                      radius: OasisRadii.md,
                      fallbackColor: p.accent,
                    ),
                    if (widget.item.downloads > 0)
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.62),
                            borderRadius:
                                BorderRadius.circular(OasisRadii.pill),
                          ),
                          child: Text(
                            '↓ ${widget.item.downloads}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: AnimatedOpacity(
                        duration: const Duration(milliseconds: 160),
                        opacity: (_hovered || widget.isCurrent) ? 1.0 : 0.0,
                        child: Material(
                          color: p.accent,
                          shape: const CircleBorder(),
                          elevation: 4,
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: widget.onPlay,
                            child: SizedBox(
                              width: 42,
                              height: 42,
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
            ),
            const SizedBox(height: 10),
            Text(
              widget.item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: widget.isCurrent ? p.accent : p.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 14,
                letterSpacing: -0.15,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              meta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: OasisText.caption.copyWith(color: p.textTertiary),
            ),
          ],
        ),
      ),
    );
  }
}
class _PillToggle extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  const _PillToggle({
    required this.label,
    this.icon,
    required this.selected,
    this.compact = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.oasis;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(OasisRadii.pill),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 160),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 14,
            vertical: compact ? 7 : 8,
          ),
          decoration: BoxDecoration(
            color: selected ? p.accent : p.surface,
            borderRadius: BorderRadius.circular(OasisRadii.pill),
            border: Border.all(color: selected ? p.accent : p.border),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: compact ? MainAxisSize.max : MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: compact ? 13 : 15,
                  color: selected ? p.onAccent : p.accent,
                ),
                SizedBox(width: compact ? 3 : 5),
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? p.onAccent : p.textSecondary,
                    fontSize: compact ? 11.2 : 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
