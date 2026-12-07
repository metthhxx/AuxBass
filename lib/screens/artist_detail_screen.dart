import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/artist.dart';
import '../models/paged_tracks.dart';
import '../models/track.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../services/audio_player_handler.dart';
import '../theme/app_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/track_playing_builder.dart';
import '../widgets/track_tile.dart';
import 'album_detail_screen.dart';

class ArtistDetailScreen extends StatefulWidget {
  final String artistName;
  final Artist? initialArtist;
  final AudioPlayerHandler audioHandler;

  const ArtistDetailScreen({
    super.key,
    required this.artistName,
    this.initialArtist,
    required this.audioHandler,
  });

  @override
  State<ArtistDetailScreen> createState() => _ArtistDetailScreenState();
}

class _ArtistDetailScreenState extends State<ArtistDetailScreen> {
  static const int _pageSize = 100;

  final ApiService _apiService = ApiService();
  final ScrollController _scrollController = ScrollController();

  Artist? _artist;
  List<Track> _tracks = [];
  int _tracksTotal = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  String? _error;
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  bool _isLoadingAllForSearch = false;

  bool get _hasMoreTracks => _tracks.length < _tracksTotal;

  Future<void> _ensureAllTracksForSearch() async {
    if (_isLoadingAllForSearch || !_hasMoreTracks) return;
    _isLoadingAllForSearch = true;
    try {
      while (_hasMoreTracks && mounted) {
        final page = await _apiService.getArtistTracksPage(
          widget.artistName,
          limit: _pageSize,
          offset: _tracks.length,
        );
        if (!mounted || page.items.isEmpty) break;
        setState(() {
          final known = _tracks.map((t) => t.id).toSet();
          _tracks.addAll(page.items.where((t) => !known.contains(t.id)));
          _tracksTotal = page.total;
        });
      }
    } catch (_) {} finally {
      _isLoadingAllForSearch = false;
    }
  }

  /// Треки с учётом поиска по названию и исполнителю.
  List<Track> get _visibleTracks {
    if (_searchQuery.isEmpty) return _tracks;
    final q = _searchQuery.toLowerCase();
    return _tracks
        .where((t) =>
            t.title.toLowerCase().contains(q) ||
            t.artist.toLowerCase().contains(q))
        .toList();
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _loadArtist();
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    // Догружаем заранее, чтобы список не «замирал» на краю.
    if (position.pixels >= position.maxScrollExtent - 400) {
      _loadMoreTracks();
    }
  }

  Future<void> _loadArtist() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Инфо и первая страница треков грузим параллельно.
      final results = await Future.wait([
        _apiService.getArtistInfo(widget.artistName),
        _apiService.getArtistTracksPage(
          widget.artistName,
          limit: _pageSize,
          offset: 0,
        ),
      ]);
      final artistInfo = results[0] as Artist;
      final firstPage = results[1] as PagedTracks;

      if (mounted) {
        setState(() {
          _artist = artistInfo;
          _tracks = List<Track>.from(firstPage.items);
          _tracksTotal = firstPage.total;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          // Показываем реальную причину, а не безликое «не удалось».
          _error = apiErrorMessage(e);
          _isLoading = false;
        });
      }
    }
  }

  /// Догрузка следующей страницы треков исполнителя.
  Future<void> _loadMoreTracks() async {
    if (_isLoadingMore || _isLoading || !_hasMoreTracks) return;
    setState(() => _isLoadingMore = true);

    try {
      final page = await _apiService.getArtistTracksPage(
        widget.artistName,
        limit: _pageSize,
        offset: _tracks.length,
      );
      if (mounted) {
        setState(() {
          // Защита от дублей, если сервер отдал пересекающуюся страницу.
          final known = _tracks.map((t) => t.id).toSet();
          _tracks.addAll(page.items.where((t) => !known.contains(t.id)));
          _tracksTotal = page.total;
          _isLoadingMore = false;
        });
      }
    } catch (_) {
      // Тихо: первая страница уже на экране, догрузка не критична.
      if (mounted) setState(() => _isLoadingMore = false);
    }
  }

  Future<void> _playAll({bool shuffle = false}) async {
    if (shuffle && _searchQuery.isEmpty && _hasMoreTracks) {
      try {
        final ids = await _apiService.getArtistTrackIds(widget.artistName, shuffle: true);
        if (ids.isNotEmpty) {
          await widget.audioHandler.playLazyShuffle(ids);
          return;
        }
      } catch (_) {}
    }
    final source = _visibleTracks;
    if (source.isEmpty) return;
    final list = List<Track>.from(source);
    if (shuffle) {
      list.shuffle();
    }
    await widget.audioHandler.playTrackList(list, 0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bg0,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: AppTheme.textPrimary),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.artistName,
          style: const TextStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.bold),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppTheme.accent))
                : _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.cloud_off_rounded, size: 60, color: AppTheme.textMuted),
                              const SizedBox(height: 12),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: AppTheme.textSecondary),
                              ),
                              const SizedBox(height: 16),
                              FilledButton.tonal(
                                onPressed: _loadArtist,
                                child: const Text('Повторить'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : _buildContent(),
          ),
          MiniPlayer(audioHandler: widget.audioHandler),
        ],
      ),
    );
  }

  Widget _buildContent() {
    final artist = _artist!;
    final avatar = artist.imageUrl ?? (_tracks.isNotEmpty ? _tracks.first.fullCoverUrl : null);

    return CustomScrollView(
      controller: _scrollController,
      slivers: [
        // Шапка исполнителя
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              children: [
                // Круглый аватар
                Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(102),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: avatar != null
                        ? CachedNetworkImage(
                            imageUrl: avatar,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(
                              color: AppTheme.bg2,
                              child: const Icon(Icons.person_rounded, size: 70, color: AppTheme.textMuted),
                            ),
                            errorWidget: (_, __, ___) => Container(
                              color: AppTheme.bg2,
                              child: const Icon(Icons.person_rounded, size: 70, color: AppTheme.textMuted),
                            ),
                          )
                        : Container(
                            color: AppTheme.bg2,
                            child: const Icon(Icons.person_rounded, size: 70, color: AppTheme.textMuted),
                          ),
                  ),
                ),
                const SizedBox(height: 16),

                // Имя
                Text(
                  artist.name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),

                // Статистика
                Text(
                  [
                    '${_tracks.length} ${_tracks.length == 1 ? "трек" : (_tracks.length > 1 && _tracks.length < 5 ? "трека" : "треков")}',
                    if (artist.albums.isNotEmpty)
                      '${artist.albums.length} ${artist.albums.length == 1 ? "альбом" : (artist.albums.length > 1 && artist.albums.length < 5 ? "альбома" : "альбомов")}',
                  ].join(' • '),
                  style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                ),
                const SizedBox(height: 18),

                // Кнопки Слушать и Шафл
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _tracks.isEmpty ? null : () => _playAll(shuffle: false),
                      icon: const Icon(Icons.play_arrow_rounded, size: 24),
                      label: const Text('Слушать всё', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                    const SizedBox(width: 12),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppTheme.bg4),
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _tracks.isEmpty ? null : () => _playAll(shuffle: true),
                      icon: const Icon(Icons.shuffle_rounded, size: 20, color: AppTheme.textPrimary),
                      label: const Text('Шафл', style: TextStyle(color: AppTheme.textPrimary)),
                    ),
                  ],
                ),
                if (_tracks.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  TextField(
                    controller: _searchController,
                    onChanged: (val) {
                      final trimmed = val.trim();
                      setState(() => _searchQuery = trimmed);
                      if (trimmed.isNotEmpty && _hasMoreTracks) {
                        _ensureAllTracksForSearch();
                      }
                    },
                    textInputAction: TextInputAction.search,
                    style: const TextStyle(
                        color: AppTheme.textPrimary, fontSize: 14),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Поиск трека у исполнителя...',
                      hintStyle: const TextStyle(
                          color: AppTheme.textMuted, fontSize: 13),
                      prefixIcon: const Icon(Icons.search_rounded,
                          color: AppTheme.accentLight, size: 20),
                      suffixIcon: _searchQuery.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear_rounded,
                                  color: AppTheme.textMuted, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            ),
                      filled: true,
                      fillColor: AppTheme.bg2,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        // Секция Альбомов (если есть)
        if (artist.albums.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  const Text(
                    'Альбомы и релизы',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.bg3,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${artist.albums.length}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.accentLight, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 190,
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                scrollDirection: Axis.horizontal,
                itemCount: artist.albums.length,
                itemBuilder: (context, idx) {
                  final album = artist.albums[idx];
                  return GestureDetector(
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => AlbumDetailScreen(
                            albumId: album.id,
                            initialAlbum: album,
                            audioHandler: widget.audioHandler,
                          ),
                        ),
                      );
                    },
                    child: Container(
                      width: 130,
                      margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: SizedBox(
                              width: 130,
                              height: 130,
                              child: album.coverUrl != null
                                  ? CachedNetworkImage(
                                      imageUrl: album.coverUrl!,
                                      fit: BoxFit.cover,
                                      placeholder: (_, __) => Container(color: AppTheme.bg2),
                                      errorWidget: (_, __, ___) => Container(
                                        color: AppTheme.bg2,
                                        child: const Icon(Icons.album_rounded, color: AppTheme.textMuted),
                                      ),
                                    )
                                  : Container(
                                      color: AppTheme.bg2,
                                      child: const Icon(Icons.album_rounded, color: AppTheme.textMuted),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            album.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                            ),
                          ),
                          Text(
                            album.year != null && album.year! > 0 ? '${album.year}' : '${album.trackCount} треков',
                            style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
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

        // Секция треков
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Text(
              _searchQuery.isNotEmpty
                  ? 'Найдено: ${_visibleTracks.length}'
                  : _tracksTotal > _tracks.length
                      ? 'Треки исполнителя (${_tracks.length} из $_tracksTotal)'
                      : 'Треки исполнителя (${_tracks.length})',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ),

        if (_tracks.isEmpty)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.all(32.0),
              child: Center(
                child: Text('Нет доступных треков', style: TextStyle(color: AppTheme.textMuted)),
              ),
            ),
          )
        else if (_visibleTracks.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
              child: Center(
                child: Column(
                  children: [
                    const Icon(Icons.search_off_rounded, size: 48, color: AppTheme.bg4),
                    const SizedBox(height: 12),
                    Text(
                      'Ничего не найдено по запросу «$_searchQuery»',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.only(bottom: 24),
            sliver: SliverList(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final visible = _visibleTracks;
                  final track = visible[index];
                  return TrackPlayingBuilder(
                    currentTrack: widget.audioHandler.currentTrackNotifier,
                    trackId: track.id,
                    builder: (context, isPlaying) {
                      return TrackTile(
                        track: track,
                        isPlaying: isPlaying,
                        audioHandler: widget.audioHandler,
                        onTap: () {
                          widget.audioHandler.playTrackList(visible, index);
                        },
                      );
                    },
                  );
                },
                childCount: _visibleTracks.length,
              ),
            ),
          ),

        // Индикатор догрузки следующей страницы
        if (_isLoadingMore)
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.4, color: AppTheme.accent),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
