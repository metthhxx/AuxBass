import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/album.dart';
import '../models/playlist.dart';
import '../models/track.dart';
import '../screens/album_detail_screen.dart';
import '../screens/artist_detail_screen.dart';
import '../screens/playlist_detail_screen.dart';
import '../services/api_exception.dart';
import '../services/api_service.dart';
import '../services/audio_player_handler.dart';
import '../theme/app_theme.dart';
import 'track_edit_dialog.dart';

/// Полноценное контекстное меню трека.
///
/// Помимо действий с очередью и плейлистами умеет:
///  * переходить к исполнителю (с выбором при нескольких артистах);
///  * переходить к альбому трека;
///  * редактировать метаданные;
///  * ставить дизлайк и убирать трек из медиатеки;
///  * копировать ссылку или текстовую подпись.
class TrackActionSheet extends StatefulWidget {
  final Track track;
  final AudioPlayerHandler audioHandler;
  final VoidCallback? onLikeChanged;
  final int? playlistId;
  final VoidCallback? onRemoveFromPlaylist;

  /// Показывать ли административные действия (правка, удаление из медиатеки).
  final bool showAdminActions;

  const TrackActionSheet({
    super.key,
    required this.track,
    required this.audioHandler,
    this.onLikeChanged,
    this.playlistId,
    this.onRemoveFromPlaylist,
    this.showAdminActions = true,
  });

  static Future<void> show(
    BuildContext context, {
    required Track track,
    required AudioPlayerHandler audioHandler,
    VoidCallback? onLikeChanged,
    int? playlistId,
    VoidCallback? onRemoveFromPlaylist,
    bool showAdminActions = true,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bg1,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => TrackActionSheet(
        track: track,
        audioHandler: audioHandler,
        onLikeChanged: onLikeChanged,
        playlistId: playlistId,
        onRemoveFromPlaylist: onRemoveFromPlaylist,
        showAdminActions: showAdminActions,
      ),
    );
  }

  /// Контекстное меню для альбома (обложка / долгий тап по карточке).
  static Future<void> showForAlbum(
    BuildContext context, {
    required Album album,
    required AudioPlayerHandler audioHandler,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bg1,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 50,
                    height: 50,
                    child: album.fullCoverUrl != null
                        ? CachedNetworkImage(
                            imageUrl: album.fullCoverUrl!,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Container(
                              color: AppTheme.bg3,
                              child: const Icon(Icons.album_rounded, color: AppTheme.textMuted),
                            ),
                          )
                        : Container(
                            color: AppTheme.bg3,
                            child: const Icon(Icons.album_rounded, color: AppTheme.textMuted),
                          ),
                  ),
                ),
                title: Text(
                  album.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                ),
                subtitle: Text(
                  album.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                ),
              ),
              const Divider(color: AppTheme.bg4),
              ListTile(
                leading: const Icon(Icons.open_in_new_rounded, color: AppTheme.accentLight),
                title: const Text('Открыть альбом', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => AlbumDetailScreen(
                        albumId: album.id,
                        initialAlbum: album,
                        audioHandler: audioHandler,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_rounded, color: AppTheme.accentLight),
                title: Text(
                  'Перейти к исполнителю ${album.artist}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.textPrimary),
                ),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ArtistDetailScreen(
                        artistName: album.artist,
                        audioHandler: audioHandler,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_rounded, color: AppTheme.accentLight),
                title: const Text('Скопировать ссылку', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  final link = 'https://aux.ganj4craft.ru/album/${album.id}';
                  Clipboard.setData(ClipboardData(text: link));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Ссылка на альбом скопирована')),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Контекстное меню для исполнителя.
  static Future<void> showForArtist(
    BuildContext context, {
    required String artistName,
    required AudioPlayerHandler audioHandler,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bg1,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                leading: const CircleAvatar(
                  backgroundColor: AppTheme.bg3,
                  child: Icon(Icons.person_rounded, color: AppTheme.textMuted),
                ),
                title: Text(
                  artistName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                ),
                subtitle: const Text(
                  'Исполнитель',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                ),
              ),
              const Divider(color: AppTheme.bg4),
              ListTile(
                leading: const Icon(Icons.open_in_new_rounded, color: AppTheme.accentLight),
                title: const Text('Открыть страницу', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ArtistDetailScreen(
                        artistName: artistName,
                        audioHandler: audioHandler,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_rounded, color: AppTheme.accentLight),
                title: const Text('Скопировать ссылку', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  final link =
                      'https://aux.ganj4craft.ru/artist/${Uri.encodeComponent(artistName)}';
                  Clipboard.setData(ClipboardData(text: link));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Ссылка на исполнителя скопирована')),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Контекстное меню для плейлиста.
  static Future<void> showForPlaylist(
    BuildContext context, {
    required Playlist playlist,
    required AudioPlayerHandler audioHandler,
    VoidCallback? onPlaylistDeleted,
  }) {
    return showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bg1,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetCtx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 50,
                    height: 50,
                    child: playlist.fullCoverUrl != null
                        ? CachedNetworkImage(
                            imageUrl: playlist.fullCoverUrl!,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Container(
                              color: AppTheme.bg3,
                              child: const Icon(Icons.queue_music_rounded,
                                  color: AppTheme.accentLight),
                            ),
                          )
                        : Container(
                            color: AppTheme.bg3,
                            child: const Icon(Icons.queue_music_rounded,
                                color: AppTheme.accentLight),
                          ),
                  ),
                ),
                title: Text(
                  playlist.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                ),
                subtitle: Text(
                  '${playlist.trackCount} треков',
                  style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                ),
              ),
              const Divider(color: AppTheme.bg4),
              ListTile(
                leading: const Icon(Icons.open_in_new_rounded, color: AppTheme.accentLight),
                title: const Text('Открыть плейлист', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => PlaylistDetailScreen(
                        playlist: playlist,
                        audioHandler: audioHandler,
                        onPlaylistDeleted: onPlaylistDeleted,
                      ),
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.share_rounded, color: AppTheme.accentLight),
                title: const Text('Скопировать ссылку', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  final link = 'https://aux.ganj4craft.ru/playlist/${playlist.id}';
                  Clipboard.setData(ClipboardData(text: link));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Ссылка на плейлист скопирована')),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  State<TrackActionSheet> createState() => _TrackActionSheetState();
}

class _TrackActionSheetState extends State<TrackActionSheet> {
  final ApiService _apiService = ApiService();
  bool _isLikeLoading = false;
  bool _isCaching = false;
  bool _isBusy = false;

  /// Локальная копия трека — обновляется после редактирования метаданных.
  late Track _track;

  @override
  void initState() {
    super.initState();
    _track = widget.track;
  }

  /// Разбивает строку артистов на отдельных исполнителей.
  List<String> get _artistNames {
    final raw = _track.artist;
    final parts = raw
        .split(RegExp(r'\s*(?:,|;|&|/|\bfeat\.?\b|\bft\.?\b|\bvs\.?\b|\bx\b)\s*',
            caseSensitive: false))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return parts.isEmpty ? [raw] : parts;
  }

  Future<void> _toggleLike() async {
    setState(() => _isLikeLoading = true);
    try {
      final newStatus = await _apiService.toggleLike(_track.id, _track.isLiked);
      if (mounted) {
        setState(() {
          _track.isLiked = newStatus;
          widget.track.isLiked = newStatus;
        });
        widget.onLikeChanged?.call();
      }
    } catch (_) {
      // Ignore
    } finally {
      if (mounted) setState(() => _isLikeLoading = false);
    }
  }

  void _showAddToPlaylistDialog() async {
    Navigator.pop(context); // закрыть меню трека
    final playlistsFuture = _apiService.getPlaylists();

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bg1,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (bCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Добавить в плейлист',
                        style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                      ),
                      TextButton.icon(
                        icon: const Icon(Icons.add_rounded, size: 20, color: AppTheme.accentLight),
                        label: const Text('Создать', style: TextStyle(color: AppTheme.accentLight, fontWeight: FontWeight.bold)),
                        onPressed: () => _showCreatePlaylistAndAdd(bCtx),
                      ),
                    ],
                  ),
                ),
                const Divider(color: AppTheme.bg4),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.45,
                  ),
                  child: FutureBuilder<List<Playlist>>(
                    future: playlistsFuture,
                    builder: (context, snapshot) {
                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24.0),
                            child: CircularProgressIndicator(color: AppTheme.accent),
                          ),
                        );
                      }
                      if (snapshot.hasError) {
                        return Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24.0),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.cloud_off_rounded, size: 36, color: AppTheme.textMuted),
                                const SizedBox(height: 10),
                                Text(
                                  apiErrorMessage(snapshot.error!),
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                                ),
                              ],
                            ),
                          ),
                        );
                      }
                      final list = snapshot.data ?? [];
                      if (list.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.all(24.0),
                            child: Text('Плейлистов пока нет', style: TextStyle(color: AppTheme.textMuted)),
                          ),
                        );
                      }
                      return ListView.builder(
                        shrinkWrap: true,
                        itemCount: list.length,
                        itemBuilder: (context, i) {
                          final pl = list[i];
                          return ListTile(
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                width: 44,
                                height: 44,
                                color: AppTheme.bg3,
                                child: pl.fullCoverUrl != null
                                    ? CachedNetworkImage(
                                        imageUrl: pl.fullCoverUrl!,
                                        fit: BoxFit.cover,
                                        errorWidget: (_, __, ___) => const Icon(Icons.queue_music_rounded, color: AppTheme.accentLight, size: 22),
                                      )
                                    : const Icon(Icons.queue_music_rounded, color: AppTheme.accentLight, size: 22),
                              ),
                            ),
                            title: Text(pl.name, style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600)),
                            subtitle: Text('${pl.trackCount} треков', style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                            onTap: () async {
                              final messenger = ScaffoldMessenger.of(context);
                              Navigator.pop(bCtx);
                              try {
                                await _apiService.addTrackToPlaylist(pl.id, _track.id);
                                messenger.showSnackBar(
                                  SnackBar(content: Text('Трек добавлен в плейлист «${pl.name}»')),
                                );
                              } catch (e) {
                                messenger.showSnackBar(
                                  SnackBar(content: Text('Ошибка добавления: $e')),
                                );
                              }
                            },
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showCreatePlaylistAndAdd(BuildContext bCtx) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AppTheme.bg2,
        title: const Text('Новый плейлист', style: TextStyle(color: AppTheme.textPrimary)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Название плейлиста'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx),
            child: const Text('Отмена', style: TextStyle(color: AppTheme.textMuted)),
          ),
          FilledButton(
            onPressed: () async {
              final name = controller.text.trim();
              if (name.isEmpty) return;
              Navigator.pop(dCtx);
              Navigator.pop(bCtx);
              final scaffoldMessenger = ScaffoldMessenger.of(context);
              try {
                final created = await _apiService.createPlaylist(name);
                await _apiService.addTrackToPlaylist(created.id, _track.id);
                scaffoldMessenger.showSnackBar(
                  SnackBar(content: Text('Плейлист «$name» создан, трек добавлен')),
                );
              } catch (e) {
                scaffoldMessenger.showSnackBar(
                  SnackBar(content: Text('Ошибка создания: $e')),
                );
              }
            },
            child: const Text('Создать'),
          ),
        ],
      ),
    );
  }

  Future<void> _cacheTrack() async {
    setState(() => _isCaching = true);
    try {
      final streamUrl = await _apiService.getStreamUrl(_track.id);
      await widget.audioHandler.cacheService.cacheTrackInBackground(_track.id, streamUrl);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Трек сохранен в кэш для офлайн-прослушивания')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Не удалось кэшировать трек: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isCaching = false);
    }
  }

  void _copyLink() {
    Navigator.pop(context);
    final link = 'https://aux.ganj4craft.ru/track/${_track.id}';
    Clipboard.setData(ClipboardData(text: link));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ссылка на трек скопирована в буфер обмена')),
    );
  }

  void _copyCaption() {
    Navigator.pop(context);
    final text = '${_track.artist} — ${_track.title}';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Название трека скопировано')),
    );
  }

  void _showShareMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bg1,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.link_rounded, color: AppTheme.accentLight),
              title: const Text('Скопировать ссылку', style: TextStyle(color: AppTheme.textPrimary)),
              onTap: () {
                Navigator.pop(sCtx);
                _copyLink();
              },
            ),
            ListTile(
              leading: const Icon(Icons.text_fields_rounded, color: AppTheme.accentLight),
              title: const Text('Скопировать «Исполнитель — Название»',
                  style: TextStyle(color: AppTheme.textPrimary)),
              onTap: () {
                Navigator.pop(sCtx);
                _copyCaption();
              },
            ),
          ],
        ),
      ),
    );
  }

  void _openArtist(String name) {
    Navigator.pop(context);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ArtistDetailScreen(
          artistName: name,
          audioHandler: widget.audioHandler,
        ),
      ),
    );
  }

  void _showArtistMenu() {
    final names = _artistNames;
    if (names.length <= 1) {
      _openArtist(names.first);
      return;
    }
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bg1,
      showDragHandle: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Выберите исполнителя',
                  style: TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                ),
              ),
            ),
            for (final name in names)
              ListTile(
                leading: const Icon(Icons.person_rounded, color: AppTheme.accentLight),
                title: Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(sCtx);
                  _openArtist(name);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openAlbum() async {
    setState(() => _isBusy = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final albumId = await _apiService.resolveAlbumIdForTrack(_track.id);
      if (!mounted) return;
      if (albumId == null) {
        setState(() => _isBusy = false);
        messenger.showSnackBar(
          const SnackBar(content: Text('Альбом для этого трека не найден')),
        );
        return;
      }
      navigator.pop();
      navigator.push(
        MaterialPageRoute(
          builder: (_) => AlbumDetailScreen(
            albumId: albumId,
            audioHandler: widget.audioHandler,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isBusy = false);
        messenger.showSnackBar(
          SnackBar(content: Text('Не удалось открыть альбом: ${apiErrorMessage(e)}')),
        );
      }
    }
  }

  Future<void> _editTrack() async {
    final messenger = ScaffoldMessenger.of(context);
    final updated = await TrackEditDialog.show(context, track: _track);
    if (updated != null && mounted) {
      setState(() {
        _track = updated;
      });
      widget.onLikeChanged?.call();
      messenger.showSnackBar(
        const SnackBar(content: Text('Трек обновлён')),
      );
    }
  }

  Future<void> _dislikeTrack() async {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    try {
      await _apiService.dislikeTrack(_track.id);
      messenger.showSnackBar(
        const SnackBar(content: Text('Трек помечен как «не нравится»')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e))),
      );
    }
  }

  Future<void> _removeFromLibrary() async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AppTheme.bg2,
        title: const Text('Убрать из медиатеки?',
            style: TextStyle(color: AppTheme.textPrimary)),
        content: Text(
          'Трек «${_track.title}» будет удалён из вашей медиатеки и канала.',
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Отмена', style: TextStyle(color: AppTheme.textMuted)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Убрать', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (mounted) Navigator.pop(context);
    try {
      await _apiService.removeTrackFromLibrary(_track.id);
      widget.onLikeChanged?.call();
      messenger.showSnackBar(
        const SnackBar(content: Text('Трек убран из медиатеки')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(apiErrorMessage(e))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final track = _track;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Шапка с информацией о треке
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 50,
                    height: 50,
                    child: track.fullCoverUrl != null
                        ? CachedNetworkImage(
                            imageUrl: track.fullCoverUrl!,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(
                              color: AppTheme.bg3,
                              child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted),
                            ),
                            errorWidget: (_, __, ___) => Container(
                              color: AppTheme.bg3,
                              child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted),
                            ),
                          )
                        : Container(
                            color: AppTheme.bg3,
                            child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted),
                          ),
                  ),
                ),
                title: Text(
                  track.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
                ),
                subtitle: Row(
                  children: [
                    Flexible(
                      child: Text(
                        track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                      ),
                    ),
                    const Text(' • ', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                    Text(track.formattedDuration, style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                    const Text(' • ', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                    const Icon(Icons.headphones_rounded, size: 13, color: AppTheme.textMuted),
                    const SizedBox(width: 3),
                    Text(track.formattedPlayCount, style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                  ],
                ),
                trailing: IconButton(
                  icon: _isLikeLoading
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent),
                        )
                      : Icon(
                          track.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                          color: track.isLiked ? AppTheme.accent : AppTheme.textMuted,
                        ),
                  onPressed: _isLikeLoading ? null : _toggleLike,
                ),
              ),
              const Divider(color: AppTheme.bg4),

              // Действия
              ListTile(
                leading: const Icon(Icons.queue_play_next_rounded, color: AppTheme.accentLight),
                title: const Text('Играть следующим', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(context);
                  widget.audioHandler.playNext(track);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Трек будет воспроизведен следующим')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add_rounded, color: AppTheme.accentLight),
                title: const Text('Добавить в плейлист', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: _showAddToPlaylistDialog,
              ),
              ListTile(
                leading: const Icon(Icons.queue_music_rounded, color: AppTheme.accentLight),
                title: const Text('Добавить в конец очереди', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: () {
                  Navigator.pop(context);
                  widget.audioHandler.addToQueue(track);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Трек добавлен в конец очереди')),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.person_rounded, color: AppTheme.accentLight),
                title: Text(
                  _artistNames.length > 1
                      ? 'Перейти к исполнителю (${_artistNames.length})'
                      : 'Перейти к исполнителю ${track.artist}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.textPrimary),
                ),
                onTap: _showArtistMenu,
              ),
              ListTile(
                leading: const Icon(Icons.album_rounded, color: AppTheme.accentLight),
                title: Text(
                  track.albumName != null && track.albumName!.trim().isNotEmpty
                      ? 'Перейти к альбому «${track.albumName}»'
                      : 'Перейти к альбому',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppTheme.textPrimary),
                ),
                trailing: _isBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent),
                      )
                    : null,
                onTap: _isBusy ? null : _openAlbum,
              ),
              ListTile(
                leading: const Icon(Icons.download_for_offline_rounded, color: AppTheme.accentLight),
                title: const Text('Сохранить в кэш', style: TextStyle(color: AppTheme.textPrimary)),
                trailing: _isCaching
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent))
                    : null,
                onTap: _isCaching ? null : _cacheTrack,
              ),
              ListTile(
                leading: const Icon(Icons.share_rounded, color: AppTheme.accentLight),
                title: const Text('Поделиться', style: TextStyle(color: AppTheme.textPrimary)),
                onTap: _showShareMenu,
              ),

              if (widget.showAdminActions) ...[
                const Divider(color: AppTheme.bg4),
                ListTile(
                  leading: const Icon(Icons.edit_rounded, color: AppTheme.accentLight),
                  title: const Text('Редактировать', style: TextStyle(color: AppTheme.textPrimary)),
                  onTap: _editTrack,
                ),
                ListTile(
                  leading: const Icon(Icons.thumb_down_alt_rounded, color: AppTheme.textSecondary),
                  title: const Text('Не нравится', style: TextStyle(color: AppTheme.textPrimary)),
                  onTap: _dislikeTrack,
                ),
                ListTile(
                  leading: const Icon(Icons.library_add_check_rounded, color: Colors.redAccent),
                  title: const Text('Убрать из медиатеки',
                      style: TextStyle(color: Colors.redAccent)),
                  onTap: _removeFromLibrary,
                ),
              ],

              if (widget.playlistId != null && widget.onRemoveFromPlaylist != null)
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                  title: const Text('Убрать из этого плейлиста', style: TextStyle(color: Colors.redAccent)),
                  onTap: () {
                    Navigator.pop(context);
                    widget.onRemoveFromPlaylist!();
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}
