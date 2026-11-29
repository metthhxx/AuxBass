import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/track.dart';
import '../services/api_service.dart';
import '../services/audio_player_handler.dart';
import '../theme/app_theme.dart';
import 'track_action_sheet.dart';

class TrackTile extends StatefulWidget {
  final Track track;
  final bool isPlaying;
  final VoidCallback onTap;
  final AudioPlayerHandler? audioHandler;
  final int? playlistId;
  final VoidCallback? onRemoveFromPlaylist;

  const TrackTile({
    super.key,
    required this.track,
    required this.isPlaying,
    required this.onTap,
    this.audioHandler,
    this.playlistId,
    this.onRemoveFromPlaylist,
  });

  @override
  State<TrackTile> createState() => _TrackTileState();
}

class _TrackTileState extends State<TrackTile> {
  final ApiService _apiService = ApiService();
  bool _isLikeLoading = false;

  Future<void> _toggleLike() async {
    setState(() => _isLikeLoading = true);
    try {
      final newStatus = await _apiService.toggleLike(widget.track.id, widget.track.isLiked);
      if (mounted) {
        setState(() {
          widget.track.isLiked = newStatus;
        });
        // F5: тактильный отклик на успешный лайк.
        HapticFeedback.lightImpact();
      }
    } catch (_) {
      // Ignore
    } finally {
      if (mounted) {
        setState(() => _isLikeLoading = false);
      }
    }
  }

  void _openActionMenu() {
    if (widget.audioHandler == null) return;
    TrackActionSheet.show(
      context,
      track: widget.track,
      audioHandler: widget.audioHandler!,
      onLikeChanged: () => setState(() {}),
      playlistId: widget.playlistId,
      onRemoveFromPlaylist: widget.onRemoveFromPlaylist,
    );
  }

  @override
  Widget build(BuildContext context) {
    final track = widget.track;
    final isCurrent = widget.isPlaying;

    // F3: TalkBack читает строку как одну сущность «трек — артист — длительность»,
    // а не как набор разрозненных Text-виджетов. excludeSemantics НЕ ставим —
    // иначе кнопки «лайк» и «⋮» станут недоступны для скринридера.
    final durationLabel = track.duration > 0 ? ', ${track.formattedDuration}' : '';
    return Semantics(
      container: true,
      button: true,
      label: '${track.title}, ${track.artist}$durationLabel',
      child: InkWell(
        onTap: widget.onTap,
        onLongPress: widget.audioHandler != null ? _openActionMenu : null,
        borderRadius: BorderRadius.circular(12),
        child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            // Обложка трека
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(
                width: 50,
                height: 50,
                child: track.fullCoverUrl != null
                    ? CachedNetworkImage(
                        imageUrl: track.fullCoverUrl!,
                        memCacheWidth: 120,
                        memCacheHeight: 120,
                        maxWidthDiskCache: 250,
                        maxHeightDiskCache: 250,
                        fit: BoxFit.cover,
                        placeholder: (_, __) => Container(
                          color: AppTheme.bg3,
                          child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted, size: 24),
                        ),
                        errorWidget: (_, __, ___) => Container(
                          color: AppTheme.bg3,
                          child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted, size: 24),
                        ),
                      )
                    : Container(
                        color: AppTheme.bg3,
                        child: const Icon(Icons.music_note_rounded, color: AppTheme.textMuted, size: 24),
                      ),
              ),
            ),
            const SizedBox(width: 14),

            // Название и артист
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? AppTheme.accentLight : AppTheme.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    children: [
                      // Имя артиста — обычный текст без обработчика нажатий.
                      // Раньше здесь стоял opaque-GestureDetector на всю ширину
                      // строки, из-за чего случайный тап по подписи уводил
                      // на страницу исполнителя вместо запуска трека.
                      // Переход к артисту доступен из меню «⋮» / долгого тапа.
                      Flexible(
                        child: Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('•', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                      const SizedBox(width: 4),
                      const Icon(Icons.headphones_rounded, size: 12, color: AppTheme.textMuted),
                      const SizedBox(width: 3),
                      Text(
                        track.formattedPlayCount,
                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Длительность трека; у играющего — эквалайзер вместо цифр
            if (isCurrent)
              const Padding(
                padding: EdgeInsets.only(right: 4),
                child: Icon(Icons.graphic_eq_rounded, color: AppTheme.accent, size: 22),
              )
            else if (track.duration > 0)
              Padding(
                padding: const EdgeInsets.only(right: 4),
                child: Text(
                  track.formattedDuration,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),

            // Лайк
            IconButton(
              icon: _isLikeLoading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, valueColor: AlwaysStoppedAnimation(AppTheme.accent)),
                    )
                  : Icon(
                      track.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: track.isLiked ? AppTheme.accent : AppTheme.textMuted,
                      size: 20,
                    ),
              tooltip: track.isLiked ? 'Убрать из избранного' : 'Добавить в избранное',
              onPressed: _isLikeLoading ? null : _toggleLike,
            ),

            // Меню трека (3 точки)
            if (widget.audioHandler != null)
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.more_vert_rounded, color: AppTheme.textMuted, size: 20),
                tooltip: 'Действия с треком',
                onPressed: _openActionMenu,
              ),
          ],
        ),
      ),
      ),
    );
  }
}
