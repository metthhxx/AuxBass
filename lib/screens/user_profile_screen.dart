import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../models/album.dart';
import '../models/paged_tracks.dart';
import '../models/playlist.dart';
import '../models/social_user.dart';
import '../models/track.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../services/audio_player_handler.dart';
import '../services/paged_virtual_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/mini_player.dart';
import '../widgets/scroll_aware_image.dart';
import '../widgets/skeleton_widgets.dart';
import '../widgets/track_playing_builder.dart';
import '../widgets/track_tile.dart';
import '../widgets/virtual_paged_list.dart';
import 'album_detail_screen.dart';
import 'playlist_detail_screen.dart';

class UserProfileScreen extends StatefulWidget {
  final int userId;
  final SocialUser? initialUser;
  final AudioPlayerHandler audioHandler;

  const UserProfileScreen({
    super.key,
    required this.userId,
    this.initialUser,
    required this.audioHandler,
  });

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen> {
  final ApiService _apiService = ApiService();
  final ScrollController _scrollController = ScrollController();
  late final PagedVirtualController<Track> _tracksController;
  SocialUser? _user;
  List<Track> _tracks = [];
  int _tracksTotal = 0;
  bool _hasMoreTracks = false;
  List<Playlist> _playlists = [];
  List<Album> _albums = [];
  bool _isLoading = true;
  bool _isFollowLoading = false;
  int _activeTab = 0; // 0: Треки, 1: Плейлисты, 2: Альбомы

  /// D8: какие секции не загрузились. Раньше частичный сбой молча
  /// превращал вкладку в пустой список — пользователь думал, что там
  /// действительно ничего нет. Теперь показываем баннер с повтором.
  final Set<String> _failedSections = <String>{};

  @override
  void initState() {
    super.initState();
    _user = widget.initialUser;
    _tracksController = PagedVirtualController<Track>(
      pageSize: 50,
      fetchPage: (offset, limit, cancelToken) async {
        final page = (offset ~/ limit) + 1;
        final paged = await _apiService.getUserLibraryPage(
          widget.userId,
          page: page,
          perPage: limit,
          cancelToken: cancelToken,
        );
        return PagedSlice(items: paged.items, total: paged.total);
      },
    );
    _loadAllUserData();
  }

  @override
  void dispose() {
    _tracksController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadAllUserData() async {
    setState(() {
      _isLoading = true;
      _failedSections.clear();
    });

    // D8: каждый запрос обрабатываем отдельно, чтобы понять, что именно
    // упало, и не терять уже полученные данные из-за одного сбоя.
    final user = await _apiService
        .getUserProfile(widget.userId)
        .then<SocialUser?>((u) => u)
        .catchError((_) {
      _failedSections.add('профиль');
      return null;
    });
    final pagedTracks = await _apiService
        .getUserLibraryPage(widget.userId, page: 1, perPage: 50)
        .then<PagedTracks?>((t) => t)
        .catchError((_) {
      _failedSections.add('треки');
      return null;
    });
    final playlists = await _apiService
        .getUserPlaylists(widget.userId)
        .then<List<Playlist>?>((p) => p)
        .catchError((_) {
      _failedSections.add('плейлисты');
      return null;
    });
    final albums = await _apiService
        .getUserAlbums(widget.userId)
        .then<List<Album>?>((a) => a)
        .catchError((_) {
      _failedSections.add('альбомы');
      return null;
    });

    if (!mounted) return;
    setState(() {
      _user = user ?? widget.initialUser ?? SocialUser(id: widget.userId);
      if (pagedTracks != null) {
        _tracksController.seedInitial(pagedTracks.items, pagedTracks.total);
        _tracks = List<Track>.from(pagedTracks.items);
        _tracksTotal = pagedTracks.total;
        _hasMoreTracks = pagedTracks.hasMore;
      }
      if (playlists != null) _playlists = playlists;
      if (albums != null) _albums = albums;
      _isLoading = false;
    });
  }

  Future<void> _toggleFollow() async {
    if (_user == null || _isFollowLoading) return;
    setState(() => _isFollowLoading = true);
    final currentlyFollowing = _user!.isFollowing;
    try {
      final success = currentlyFollowing
          ? await _apiService.unfollowUser(_user!.id)
          : await _apiService.followUser(_user!.id);

      if (mounted) {
        setState(() {
          _isFollowLoading = false;
          if (success) {
            _user!.isFollowing = !currentlyFollowing;
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isFollowLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(apiErrorMessage(e)),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _playAll({bool shuffle = false}) async {
    if (shuffle && _hasMoreTracks) {
      try {
        final ids = await _apiService.getUserLibraryTrackIds(widget.userId, sortBy: 'random');
        if (ids.isNotEmpty) {
          await widget.audioHandler.playLazyShuffle(ids);
          return;
        }
      } catch (_) {}
    }
    final loaded = _tracksController.loadedItems;
    if (loaded.isEmpty) return;
    final list = List<Track>.from(loaded);
    if (shuffle) list.shuffle();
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
          _user?.displayName ?? 'Профиль',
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
                : _buildProfileContent(),
          ),
          MiniPlayer(audioHandler: widget.audioHandler),
        ],
      ),
    );
  }

  Widget _buildProfileContent() {
    final user = _user!;
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (_activeTab != 0) return false;
        return handleVirtualScrollNotification(
          n,
          _tracksController,
          66.0,
          leadingOffset: 300.0,
        );
      },
      child: ScrollImageScope(
        isFastScrolling: _tracksController.isFastScrollingNotifier,
        child: CustomScrollView(
          controller: _scrollController,
          slivers: [
        // Карточка пользователя
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            child: Column(
              children: [
                // Аватар
                Container(
                  width: 100,
                  height: 100,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withAlpha(77),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipOval(
                    child: user.fullAvatarUrl != null
                        ? CachedNetworkImage(
                            imageUrl: user.fullAvatarUrl!,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(
                              color: AppTheme.bg3,
                              child: Center(
                                child: Text(
                                  user.displayName.replaceFirst(RegExp(r'^@+'), '').trim().characters.firstOrNull?.toUpperCase() ?? 'U',
                                  style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: AppTheme.accentLight),
                                ),
                              ),
                            ),
                            errorWidget: (_, __, ___) => Container(
                              color: AppTheme.bg3,
                              child: Center(
                                child: Text(
                                  user.displayName.replaceFirst(RegExp(r'^@+'), '').trim().characters.firstOrNull?.toUpperCase() ?? 'U',
                                  style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: AppTheme.accentLight),
                                ),
                              ),
                            ),
                          )
                        : Container(
                            color: AppTheme.bg3,
                            child: Center(
                              child: Text(
                                user.displayName.replaceFirst(RegExp(r'^@+'), '').trim().characters.firstOrNull?.toUpperCase() ?? 'U',
                                style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold, color: AppTheme.accentLight),
                              ),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 14),

                // Имя
                Text(
                  user.displayName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.textPrimary,
                  ),
                ),
                if (user.username != null && user.username!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    '@${user.username!.replaceFirst('@', '').trim()}',
                    style: const TextStyle(fontSize: 14, color: AppTheme.accentLight),
                  ),
                ],

                // Канал
                if (user.channelTitle != null && user.channelTitle!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.bg2,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.campaign_rounded, size: 16, color: AppTheme.textMuted),
                        const SizedBox(width: 6),
                        Text(
                          user.channelTitle!,
                          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 16),

                // Статистика (счетчики)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildStatCol('${_tracks.isNotEmpty ? _tracks.length : user.trackCount}', 'Треков'),
                    const SizedBox(width: 24),
                    _buildStatCol('${user.followersCount}', 'Подписчиков'),
                    const SizedBox(width: 24),
                    _buildStatCol('${user.followingCount}', 'Подписок'),
                  ],
                ),
                const SizedBox(height: 18),

                // Кнопки: Подписаться, Слушать, Шафл
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: user.isFollowing ? AppTheme.bg3 : AppTheme.accent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _isFollowLoading ? null : _toggleFollow,
                      child: _isFollowLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(
                              user.isFollowing ? 'Вы подписаны' : 'Подписаться',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                    ),
                    if (_tracks.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      FilledButton.tonalIcon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.bg2,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () => _playAll(shuffle: false),
                        icon: const Icon(Icons.play_arrow_rounded, size: 20, color: AppTheme.accentLight),
                        label: const Text('Слушать', style: TextStyle(color: AppTheme.textPrimary)),
                      ),
                      const SizedBox(width: 10),
                      IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          backgroundColor: AppTheme.bg2,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () => _playAll(shuffle: true),
                        icon: const Icon(Icons.shuffle_rounded, size: 20, color: AppTheme.textPrimary),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 18),

                // Табы контента пользователя
                Row(
                  children: [
                    _buildSubTab(
                      0,
                      'Треки (${_tracksController.total > 0 ? _tracksController.total : _tracksTotal})',
                    ),
                    const SizedBox(width: 8),
                    _buildSubTab(1, 'Плейлисты (${_playlists.length})'),
                    const SizedBox(width: 8),
                    _buildSubTab(2, 'Альбомы (${_albums.length})'),
                  ],
                ),
              ],
            ),
          ),
        ),

        // D8: баннер о частичном сбое загрузки с кнопкой повтора.
        if (_failedSections.isNotEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.bg2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orangeAccent.withAlpha(90)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.cloud_off_rounded, size: 18, color: Colors.orangeAccent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Не удалось загрузить: ${_failedSections.join(', ')}',
                        style: const TextStyle(fontSize: 12.5, color: AppTheme.textSecondary),
                      ),
                    ),
                    TextButton(
                      onPressed: _loadAllUserData,
                      child: const Text('Повторить'),
                    ),
                  ],
                ),
              ),
            ),
          ),

        // Содержимое активного таба
        if (_activeTab == 0) ...[
          if (_tracks.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(40.0),
                child: Center(
                  child: Text(
                    _failedSections.contains('треки')
                        ? 'Не удалось загрузить треки'
                        : 'У пользователя пока нет треков',
                    style: const TextStyle(color: AppTheme.textMuted),
                  ),
                ),
              ),
            )
          else
            ListenableBuilder(
              listenable: _tracksController,
              builder: (context, _) {
                return SliverPadding(
                  padding: const EdgeInsets.only(bottom: 24),
                  sliver: SliverFixedExtentList(
                    itemExtent: 66.0,
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final track = _tracksController.itemAt(index);
                        if (track == null) return const TrackSkeleton();
                        return TrackPlayingBuilder(
                          currentTrack: widget.audioHandler.currentTrackNotifier,
                          trackId: track.id,
                          builder: (context, isPlaying) {
                            return TrackTile(
                              track: track,
                              isPlaying: isPlaying,
                              audioHandler: widget.audioHandler,
                              onTap: () {
                                final loaded = _tracksController.loadedItems;
                                final queueIdx = loaded.indexWhere((t) => t.id == track.id);
                                widget.audioHandler.playTrackList(
                                  loaded,
                                  queueIdx >= 0 ? queueIdx : 0,
                                );
                              },
                            );
                          },
                        );
                      },
                      childCount: _tracksController.total,
                    ),
                  ),
                );
              },
            ),
        ] else if (_activeTab == 1) ...[
          if (_playlists.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(40.0),
                child: Center(
                  child: Text(
                    _failedSections.contains('плейлисты')
                        ? 'Не удалось загрузить плейлисты'
                        : 'У пользователя нет публичных плейлистов',
                    style: const TextStyle(color: AppTheme.textMuted),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final pl = _playlists[index];
                    return Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.bg2,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: ListTile(
                        leading: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppTheme.bg3,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.queue_music_rounded, color: AppTheme.accentLight),
                        ),
                        title: Text(pl.name, style: const TextStyle(fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                        subtitle: Text('${pl.trackCount} треков', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => PlaylistDetailScreen(
                                playlist: pl,
                                audioHandler: widget.audioHandler,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                  childCount: _playlists.length,
                ),
              ),
            ),
        ] else if (_activeTab == 2) ...[
          if (_albums.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(40.0),
                child: Center(
                  child: Text(
                    _failedSections.contains('альбомы')
                        ? 'Не удалось загрузить альбомы'
                        : 'У пользователя нет добавленных альбомов',
                    style: const TextStyle(color: AppTheme.textMuted),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  childAspectRatio: 0.78,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final alb = _albums[index];
                    return GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AlbumDetailScreen(
                              albumId: alb.id,
                              initialAlbum: alb,
                              audioHandler: widget.audioHandler,
                            ),
                          ),
                        );
                      },
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppTheme.bg2,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: ClipRRect(
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: alb.coverUrl != null
                                      ? CachedNetworkImage(
                                          imageUrl: alb.coverUrl!,
                                          fit: BoxFit.cover,
                                          placeholder: (_, __) => Container(color: AppTheme.bg3),
                                          errorWidget: (_, __, ___) => Container(
                                            color: AppTheme.bg3,
                                            child: const Icon(Icons.album_rounded, color: AppTheme.textMuted, size: 40),
                                          ),
                                        )
                                      : Container(
                                          color: AppTheme.bg3,
                                          child: const Icon(Icons.album_rounded, color: AppTheme.textMuted, size: 40),
                                        ),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(10.0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    alb.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.textPrimary),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    alb.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  childCount: _albums.length,
                ),
              ),
            ),
        ],
      ],
    ),
    ),
    );
  }

  Widget _buildStatCol(String count, String label) {
    return Column(
      children: [
        Text(
          count,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
      ],
    );
  }

  Widget _buildSubTab(int index, String title) {
    final isSelected = _activeTab == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _activeTab = index),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.accent.withAlpha(50) : AppTheme.bg2,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? AppTheme.accent : Colors.transparent,
              width: 1,
            ),
          ),
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? AppTheme.accentLight : AppTheme.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
